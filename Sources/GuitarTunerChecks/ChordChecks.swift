import Foundation
import GuitarTunerKit

/// Renders a voicing as audio: every sounding string with a decaying harmonic series.
private func renderChord(
    _ voicing: ChordVoicing,
    sampleRate: Double = 48_000,
    count: Int = 8192,
    amplitude: Double = 0.22,
    detuneCents: Double = 0,
    mutedStrings: Set<Int> = [],
    extraMIDINotes: [Int] = []
) -> [Float] {
    var samples = [Float](repeating: 0, count: count)
    let harmonicWeights = [1.0, 0.7, 0.5, 0.35, 0.25, 0.18]

    var midiNotes: [Int] = []
    for index in 0..<voicing.frets.count where !mutedStrings.contains(index) {
        if let note = voicing.note(forStringIndex: index) { midiNotes.append(note.midiNumber) }
    }
    midiNotes.append(contentsOf: extraMIDINotes)

    for midi in midiNotes {
        let fundamental = NoteMath.frequency(midiNumber: Double(midi)) * pow(2, detuneCents / 1200)
        for (offset, weight) in harmonicWeights.enumerated() {
            let frequency = fundamental * Double(offset + 1)
            guard frequency < sampleRate / 2 else { break }
            let step = 2 * Double.pi * frequency / sampleRate
            for index in 0..<count {
                samples[index] += Float(amplitude * weight * sin(step * Double(index)))
            }
        }
    }

    let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
    if peak > 0.95 {
        let scale = 0.95 / peak
        for index in samples.indices { samples[index] *= scale }
    }
    return samples
}

private func detect(
    _ samples: [Float],
    detection: inout ChordDetection,
    analyzer: ChromaAnalyzer,
    detector: ChordDetector,
    sampleRate: Double = 48_000
) {
    let chroma = analyzer.analyze(samples: samples, sampleRate: sampleRate)
    detection = detector.detect(chroma)
}

private func chroma(
    root: NoteName,
    quality: ChordQuality,
    bassMIDINote: Int = 36
) -> ChromaProfile {
    var weights = [Double](repeating: 0, count: ChromaProfile.pitchClassCount)
    for pitchClass in quality.pitchClasses(abovePitchClass: root.rawValue) {
        weights[pitchClass] = 1
    }
    var strengths = [Double](repeating: 0, count: 49)
    let bassIndex = bassMIDINote - ChromaAnalyzer.defaultFirstMIDINote
    if strengths.indices.contains(bassIndex) {
        strengths[bassIndex] = 1
    }
    return ChromaProfile(
        weights: weights,
        noteStrengths: strengths,
        firstMIDINote: ChromaAnalyzer.defaultFirstMIDINote,
        isSilent: false
    )
}

func runChordChecks(_ runner: CheckRunner) {
    runner.group("Chord library")
    let emptyProfile = ChromaProfile()
    runner.near(emptyProfile.bassWeight(ofPitchClass: 0, belowMIDINote: 35), 0, accuracy: 0, "empty bass range")
    runner.near(emptyProfile.bassWeight(ofPitchClass: 0, belowMIDINote: 48), 0, accuracy: 0, "empty note strengths")
    let bassProfile = ChromaProfile(noteStrengths: [0.2, 0.7, 0.4], firstMIDINote: 36, isSilent: false)
    runner.near(bassProfile.bassWeight(ofPitchClass: 0, belowMIDINote: 35), 0, accuracy: 0, "bass limit below range")
    runner.near(bassProfile.bassWeight(ofPitchClass: 1, belowMIDINote: 38), 0.7, accuracy: 1e-12, "bass weight in range")

    runner.greater(ChordLibrary.guitar.count, 40, "library size")
    for voicing in ChordLibrary.guitar {
        runner.equal(voicing.frets.count, 6, "\(voicing.name) has six string slots")
        runner.expect(voicing.soundingStringCount >= 3, "\(voicing.name) sounds at least three strings")
        runner.expect(
            voicing.hasAllDefiningTones,
            "\(voicing.name) sounds every note the chord implies (has \(voicing.pitchClasses.sorted()), wants \(voicing.chordPitchClasses.sorted()))"
        )
    }

    let ids = ChordLibrary.guitar.map(\.id)
    runner.equal(Set(ids).count, ids.count, "voicing ids are unique")

    // Spot-check a few shapes against their frets.
    if let c = ChordLibrary.voicing(id: "C") {
        runner.equal(c.notes.map { $0.description() }, ["C3", "E3", "G3", "C4", "E4"], "open C notes")
        runner.equal(c.frets.compactMap { $0 }.count, 5, "open C sounds five strings")
    }
    if let e = ChordLibrary.voicing(id: "E") {
        runner.equal(e.notes.map { $0.description() }, ["E2", "B2", "E3", "G♯3", "B3", "E4"], "open E notes")
    }
    if let am7 = ChordLibrary.voicing(id: "Am7"), let c6 = ChordLibrary.voicing(id: "C6") {
        runner.equal(
            am7.chordPitchClasses,
            c6.chordPitchClasses,
            "Am7 and C6 are the same notes (the detector must use the bass to choose)"
        )
    }

    // MARK: - Detection

    runner.group("Chord detection")

    let analyzer = ChromaAnalyzer()
    let detector = ChordDetector()

    let silent = analyzer.analyze(samples: [Float](repeating: 0, count: 8192), sampleRate: 48_000)
    runner.expect(silent.isSilent, "silence produces no chroma")
    runner.isNil(detector.detect(silent).name, "silence detects no chord")

    let noise = CheckSignals.whiteNoise(count: 8192, amplitude: 0.2, seed: 3)
    let noiseDetection = detector.detect(analyzer.analyze(samples: noise, sampleRate: 48_000))
    runner.less(noiseDetection.confidence, 0.4, "white noise is not a confident chord")

    // Low-scoring templates are retained for diagnostics but are not a named result.
    let flatNoiseLikeChroma = ChromaProfile(
        weights: [Double](repeating: 1, count: 12),
        isSilent: false
    )
    let lowEvidence = detector.detect(flatNoiseLikeChroma)
    runner.equal(lowEvidence.evidence, .insufficientEvidence, "a low-scoring match is marked insufficient")
    runner.isNil(lowEvidence.best, "a low-scoring candidate is not exposed as the recognised chord")
    runner.isNotNil(lowEvidence.leadingCandidate, "the raw leading candidate is retained for diagnostics")

    // The quality picker and detector use the same candidate space. Diminished and
    // augmented chords are symmetric, so their bass note selects the root.
    runner.equal(
        Set(ChordLibrary.detectableQualities),
        Set(ChordQuality.allCases),
        "every quality offered by the app has a detector template"
    )
    for quality in ChordQuality.allCases {
        let result = detector.detect(chroma(root: .c, quality: quality))
        runner.equal(
            result.name,
            NoteName.c.sharpName + quality.symbol,
            "\(quality.rawValue) is detected with C in the bass"
        )
    }

    // A single note is not a chord.
    let singleNote = renderChord(
        ChordVoicing(id: "E2", root: .e, quality: .power, frets: [0, nil, nil, nil, nil, nil])
    )
    var singleDetection = ChordDetection.none
    detect(singleNote, detection: &singleDetection, analyzer: analyzer, detector: detector)
    runner.isNil(singleDetection.name, "a lone low E is not reported as a chord")
    runner.expect(
        singleDetection.quality != .major,
        "a lone low E does not become an E major (harmonics are not folded into the chroma)"
    )

    // Every voicing in the library should be recognised as itself.
    var correct = 0
    var mismatches: [String] = []
    for voicing in ChordLibrary.guitar {
        let audio = renderChord(voicing)
        var result = ChordDetection.none
        detect(audio, detection: &result, analyzer: analyzer, detector: detector)
        if result.name == voicing.name {
            correct += 1
        } else {
            let leading = result.leadingCandidate.map { "\($0.name) \(String(format: "%.2f", $0.score))" } ?? "—"
            mismatches.append(
                "\(voicing.name) → \(result.name ?? "—") " +
                "(raw \(leading), confidence \(String(format: "%.2f", result.confidence)), " +
                "evidence \(result.evidence.rawValue))"
            )
        }
    }
    runner.equal(correct, ChordLibrary.guitar.count, "every library voicing is identified (misses: \(mismatches.joined(separator: ", ")))")

    // MARK: - Chord quality

    // Low tunings extend the chroma range below the old C2 floor.
    runner.equal(
        ChromaAnalyzer.midiRange(for: .standardGuitar).lowerBound,
        ChromaAnalyzer.defaultFirstMIDINote,
        "standard guitar keeps the C2 analysis floor"
    )
    runner.equal(ChromaAnalyzer.midiRange(for: .baritoneB).lowerBound, 35, "baritone reaches B1")
    runner.equal(ChromaAnalyzer.midiRange(for: .sevenStringStandard).lowerBound, 35, "7-string reaches B1")
    runner.equal(ChromaAnalyzer.midiRange(for: .eightStringStandard).lowerBound, 30, "8-string reaches F♯1")
    runner.equal(ChromaAnalyzer.midiRange(for: .bassFiveString).lowerBound, 23, "5-string bass reaches B0")

    let lowRangeCases: [(name: String, tuning: TuningPreset, frets: [Int?], root: NoteName, midi: Int)] = [
        ("B0", .bassFiveString, [0, 7, nil, nil, nil], .b, 23),
        ("E1", .bassFiveString, [5, 7, nil, nil, nil], .e, 28),
        ("B1", .sevenStringStandard, [0, 7, nil, nil, nil, nil, nil], .b, 35),
        ("F♯1", .eightStringStandard, [0, 7, nil, nil, nil, nil, nil, nil], .fSharp, 30),
    ]
    for testCase in lowRangeCases {
        let lowAnalyzer = ChromaAnalyzer()
        lowAnalyzer.configure(for: testCase.tuning, capoFret: 0, referencePitch: 440)
        let voicing = ChordVoicing(
            id: "low-\(testCase.name)",
            root: testCase.root,
            quality: .power,
            tuning: testCase.tuning,
            frets: testCase.frets
        )
        let profile = lowAnalyzer.analyze(
            samples: renderChord(voicing, count: 32768),
            sampleRate: 48_000
        )
        runner.greater(
            profile.strength(ofMIDINote: testCase.midi),
            0.5,
            "the harmonic profile sees the \(testCase.name) fundamental"
        )
    }
    let bassAnalyzer = ChromaAnalyzer()
    bassAnalyzer.configure(for: .bassFiveString, capoFret: 0, referencePitch: 440)
    runner.equal(bassAnalyzer.firstMIDINote, 23, "bass chroma starts at B0")
    runner.greater(bassAnalyzer.maximumWindowSize, 16384, "B0 uses a longer FFT window")

    let qualityCases: [(id: String, quality: ChordQuality)] = [
        ("E", .major), ("Em", .minor), ("E7", .dominantSeventh), ("Emaj7", .majorSeventh),
        ("Em7", .minorSeventh), ("Esus4", .sus4), ("E5", .power),
        ("A", .major), ("Am", .minor), ("Am7", .minorSeventh), ("Amaj7", .majorSeventh),
        ("D7", .dominantSeventh), ("Dm7", .minorSeventh), ("Bm7♭5", .halfDiminished),
        ("C6", .six), ("Cadd9", .addNine), ("Asus2", .sus2), ("Csus4", .sus4),
    ]
    for testCase in qualityCases {
        guard let voicing = ChordLibrary.voicing(id: testCase.id) else {
            runner.expect(false, "library is missing \(testCase.id)")
            continue
        }
        var result = ChordDetection.none
        detect(renderChord(voicing), detection: &result, analyzer: analyzer, detector: detector)
        runner.equal(
            result.quality,
            testCase.quality,
            "\(testCase.id) is heard as \(testCase.quality.displayName) (got \(result.name ?? "—"))"
        )
        runner.equal(result.root, voicing.root, "\(testCase.id) root")
    }

    // Detuned by a fifth of a semitone: still the same chord.
    if let voicing = ChordLibrary.voicing(id: "G") {
        var result = ChordDetection.none
        detect(renderChord(voicing, detuneCents: -20), detection: &result, analyzer: analyzer, detector: detector)
        runner.equal(result.name, "G", "G major is still G 20 cents flat")
        detect(renderChord(voicing, detuneCents: 20), detection: &result, analyzer: analyzer, detector: detector)
        runner.equal(result.name, "G", "G major is still G 20 cents sharp")
    }

    // Confidence ordering: a clean chord beats noise.
    if let voicing = ChordLibrary.voicing(id: "C") {
        var clean = ChordDetection.none
        detect(renderChord(voicing), detection: &clean, analyzer: analyzer, detector: detector)
        runner.greater(clean.confidence, 0.5, "a clean C major is confident (\(String(format: "%.2f", clean.confidence)))")
        runner.greater(clean.confidence, noiseDetection.confidence, "clean chord is more confident than noise")
    }

    // MARK: - Practice evaluation

    runner.group("Chord practice")

    let evaluator = ChordEvaluator()
    guard let cMajor = ChordLibrary.voicing(id: "C") else {
        runner.expect(false, "library is missing C")
        return
    }

    var detection = ChordDetection.none
    detect(renderChord(cMajor), detection: &detection, analyzer: analyzer, detector: detector)
    let perfect = evaluator.evaluate(
        chroma: analyzer.analyze(samples: renderChord(cMajor), sampleRate: 48_000),
        target: cMajor,
        detection: detection
    )
    runner.expect(perfect.isCorrect, "a clean C major passes (score \(String(format: "%.2f", perfect.score)), \(perfect.summary))")
    runner.equal(perfect.missingNoteNames, [], "no notes are missing")
    runner.equal(perfect.unexpectedNoteNames, [], "no extra notes")

    // The 3rd string is the only source of G in an open C: mute it and the G must be
    // reported missing (that is the useful feedback for a learner).
    let missingG = evaluator.evaluate(
        chroma: analyzer.analyze(samples: renderChord(cMajor, mutedStrings: [3]), sampleRate: 48_000),
        target: cMajor,
        detection: nil
    )
    runner.equal(missingG.missingNoteNames, ["G"], "muting the 3rd string is reported as a missing G")
    runner.expect(!missingG.isCorrect, "an incomplete chord is not correct")
    runner.less(missingG.score, perfect.score, "incomplete chord scores lower")

    // An F♯ does not belong in C major.
    let extraSharp = evaluator.evaluate(
        chroma: analyzer.analyze(
            samples: renderChord(cMajor, extraMIDINotes: [66]), // F♯4
            sampleRate: 48_000
        ),
        target: cMajor,
        detection: nil
    )
    runner.equal(extraSharp.unexpectedNoteNames, ["F♯"], "an added F♯ is reported as extra")
    runner.expect(!extraSharp.isCorrect, "a chord with an extra note is not correct")

    // Playing a different chord than the target must not score as correct.
    if let gMajor = ChordLibrary.voicing(id: "G") {
        let wrongChord = evaluator.evaluate(
            chroma: analyzer.analyze(samples: renderChord(gMajor), sampleRate: 48_000),
            target: cMajor,
            detection: nil
        )
        runner.expect(!wrongChord.isCorrect, "playing G against a C target is not correct")
        runner.expect(
            !wrongChord.missingNoteNames.isEmpty || !wrongChord.unexpectedNoteNames.isEmpty,
            "the wrong chord is explained (\(wrongChord.summary))"
        )
    }

    // Per-string feedback: every sounding string of a clean chord reads correct.
    let stringVerdicts = perfect.strings.map(\.verdict)
    runner.expect(
        stringVerdicts.allSatisfy { $0 == .correct },
        "every string of a clean open C reads correct (\(perfect.strings.map { "\($0.label):\($0.verdict.rawValue)" }.joined(separator: " ")))"
    )
}
