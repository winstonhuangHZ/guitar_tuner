import Foundation
import GuitarTunerKit

func runLearningChecks(_ runner: CheckRunner) {
    runner.group("Learning questions")
    for mode in LearningMode.allCases {
        let first = LearningQuestions.make(mode: mode, difficulty: .beginner, count: 10,
                                           tuning: .dropD, capo: 2, seed: 42)
        let repeatRun = LearningQuestions.make(mode: mode, difficulty: .beginner, count: 10,
                                               tuning: .dropD, capo: 2, seed: 42)
        runner.equal(first, repeatRun, "\(mode) is deterministic")
        runner.equal(first.count, 10, "\(mode) generates a full session")
        for question in first {
            if !mode.usesMicrophone && mode != .build {
                runner.expect(question.choices.indices.contains(question.correct), "answer index is playable")
                runner.equal(Set(question.choices).count, question.choices.count, "choice names are distinct")
            }
            if let diagram = question.diagram {
                runner.equal(diagram.tuning.strings.map(\.midiNumber), TuningPreset.dropD.strings.map(\.midiNumber),
                             "diagram uses the selected tuning")
                runner.equal(diagram.pitchClasses, diagram.chordPitchClasses, "diagram sounds as its chord")
            }
            if mode == .shape {
                runner.equal(Set(question.shapes.map(\.pitchClasses)).count, 4, "no equivalent shapes in options")
            }
        }
    }

    let intervals = LearningQuestions.make(mode: .interval, difficulty: .beginner, count: 20,
                                          tuning: .standardGuitar, intervalStyle: 1, seed: 7)
    for question in intervals {
        runner.expect(question.audio[0][0] > question.audio[1][0], "descending interval order")
    }
    let deviations = LearningQuestions.make(mode: .sharpFlat, difficulty: .advanced, count: 20,
                                            tuning: .standardGuitar, seed: 7)
    for question in deviations {
        let cents = (question.audio[1][0] - question.audio[0][0]) * 100
        runner.near(abs(cents), 5, accuracy: 0.000001, "advanced sharp/flat offset")
        runner.equal(question.choices[question.correct], cents > 0 ? "Sharp" : "Flat", "sharp/flat direction")
    }
    let switching = LearningQuestions.make(mode: .switching, difficulty: .beginner, count: 5,
                                          tuning: .standardGuitar, seed: 7).map(\.explanation)
    runner.equal(Set(switching).count, 2, "switching uses two chords")
    runner.equal(Array(switching.prefix(3)), [switching[0], switching[1], switching[0]], "switching alternates")
    runner.expect(LearningQuestions.make(mode: .shape, difficulty: .beginner, count: 10,
                                         tuning: .chromatic, seed: 4).isEmpty, "no unplayable chromatic shapes")

    let c = ChordChoice(root: .c, quality: .major)
    let single = LearningQuestions.make(mode: .play, difficulty: .beginner, count: 3,
                                       tuning: .standardGuitar, capo: 2, chordRange: [c], seed: 7)
    runner.equal(single.map(\.explanation), ["D", "D", "D"], "single target and capo sounding name")
    runner.expect(!LearningMode.play.requiresSilenceBeforeAnswer, "Play the Chord listens without waiting for silence")
    runner.expect(LearningMode.switching.requiresSilenceBeforeAnswer, "chord switching keeps its transition rule")
    if let item = single.first {
        let detector = ChordDetector()
        let cMajor = detector.detect(ChromaProfile(
            weights: (0..<12).map { [0, 4, 7].contains($0) ? 1.0 : 0 }, isSilent: false
        ))
        let dMajor = detector.detect(ChromaProfile(
            weights: (0..<12).map { [2, 6, 9].contains($0) ? 1.0 : 0 }, isSilent: false
        ))
        let dMinor = detector.detect(ChromaProfile(
            weights: (0..<12).map { [2, 5, 9].contains($0) ? 1.0 : 0 }, isSilent: false
        ))
        runner.expect(item.matchesDetectedChord(dMajor, capo: 2), "recognized sounding chord passes directly")
        runner.expect(!item.matchesDetectedChord(cMajor, capo: 2), "untransposed shape is not the sounding target")
        runner.expect(!item.matchesDetectedChord(dMinor, capo: 2), "wrong chord quality does not pass")
        runner.expect(!item.matchesDetectedChord(.none, capo: 2), "silence does not pass")
    }
    let e: Set<Int> = [4, 8, 11]
    let e5: Set<Int> = [4, 11]
    var repeated = ChordAttackGate()
    runner.expect(repeated.allowsAnswer(for: e, rms: 0.054414), "first strum can score immediately")
    repeated.consume(e, rms: 0.054414)
    // Successive 10 Hz frames of the same E major, from a decaying PCM strum.
    for rms in [0.046017, 0.037826, 0.031133, 0.026033, 0.021460, 0.017286, 0.012849, 0.009241] {
        runner.expect(!repeated.allowsAnswer(for: e, rms: rms), "a sustained E cannot answer another E")
    }
    runner.expect(repeated.allowsAnswer(for: e, rms: 0.024543), "a second strum rearms while the chord is ringing")
    runner.expect(repeated.allowsAnswer(for: e, rms: 0.044728), "the rearm persists until E is recognised again")
    repeated.consume(e, rms: 0.044728)
    runner.expect(!repeated.allowsAnswer(for: e, rms: 0.057), "growth within the attack is not a second answer")
    runner.expect(!repeated.allowsAnswer(for: e5, rms: 0.034000), "a major chord decay cannot score its power chord")
    repeated.consume(e5, rms: 0.032000)
    runner.expect(!repeated.allowsAnswer(for: e, rms: 0.042000), "a later chord tone in the same strum cannot score the next prompt")
    runner.expect(repeated.allowsAnswer(for: [0, 4, 7], rms: 0.030), "a different target does not require a pause")

    let build = LearningQuestions.make(mode: .build, difficulty: .beginner, count: 1,
                                      tuning: .standardGuitar, capo: 2, chordRange: [c], seed: 7)
    runner.equal(build.first?.requiredPitchClasses, Set([2, 6, 9]), "Build the Chord requires all sounding notes")
    let mixed = LearningQuestions.make(mode: .name, difficulty: .beginner, count: 4,
                                      tuning: .standardGuitar, mixedChordQuiz: true, seed: 7)
    runner.equal(mixed.map { !$0.shapes.isEmpty }, [false, true, false, true], "mixed quiz includes both directions")
    let memory = LearningQuestions.make(mode: .memory, difficulty: .beginner, count: 8,
                                       tuning: .standardGuitar, seed: 7)
    runner.equal(Set(memory.map(\.explanation)).count, 8, "memory draws every open chord before repeating")
    runner.expect(memory.allSatisfy { $0.shapes[$0.correct] == $0.diagram },
                  "memory options contain the actual previewed shape")

    for mode in [LearningMode.interval, .quality, .scale, .relative, .progression] {
        let items = LearningQuestions.make(mode: mode, difficulty: .beginner, count: 20,
                                           tuning: .standardGuitar, seed: 65)
        runner.expect(zip(items, items.dropFirst()).allSatisfy { $0.explanation != $1.explanation },
                      "\(mode) avoids adjacent skill repeats")
    }
    let guitarQuality = LearningQuestions.make(mode: .quality, difficulty: .beginner, count: 10,
        tuning: .standardGuitar, capo: 2, guitarChordAudio: true, seed: 7)
    for q in guitarQuality {
        guard let stroke = q.guitarVoicings?[1] else {
            runner.expect(false, "eligible chord quality questions use a guitar triad")
            continue
        }
        runner.equal(ToneSynthesizer.guitarDownstroke(of: stroke, capoFret: 2).map(\.stringIndex),
                     [2, 3, 4], "major and minor listening examples use the same strings")
        runner.equal(q.audio[1], stroke.notes.map { Double($0.midiNumber + 2) }, "the guitar renderer keeps all ear-training pitches")
        runner.equal(q.audio[0], [q.audio[1][0]], "the reference root matches the chord")
    }
    let neutralQuality = LearningQuestions.make(mode: .quality, difficulty: .advanced, count: 10,
        tuning: .standardGuitar, guitarChordAudio: true, seed: 7)
    runner.expect(neutralQuality.allSatisfy { $0.guitarVoicings == nil },
                  "unavailable guitar coverage keeps the entire harder exercise neutral")
    let pair = LearningQuestion.pitchPair(first: 60, second: 60.35)
    runner.expect(pair.guitarVoicings == nil, "Pitch Challenge keeps both notes on the same neutral voice")
    runner.equal(pair.eventBeats, [2, 1, 2], "pitch playback schedules equal notes around a gap")
    runner.expect(pair.audio[1].isEmpty, "pitch pair gap is silent")
    let frequencyA = NoteMath.frequency(midiNumber: pair.audio[0][0])
    let frequencyB = NoteMath.frequency(midiNumber: pair.audio[2][0])
    runner.near(1200 * log2(frequencyB / frequencyA), 35, accuracy: 0.000001, "fractional MIDI preserves cents")
    let taps = LearningQuestions.make(mode: .rhythm, difficulty: .beginner, count: 1,
                                      tuning: .standardGuitar, tapRhythm: true, seed: 7)
    if let item = taps.first, let offsets = item.tapOffsets {
        runner.equal(item.audio.indices.filter { !item.audio[$0].isEmpty }, offsets, "audible events match tap targets")
        let times = offsets.map { 5 + Double($0) * item.beatSeconds }
        runner.expect(RhythmTaps.matches(times, offsets: offsets, beatSeconds: item.beatSeconds), "matching taps pass")
        runner.expect(!RhythmTaps.matches(times.map { $0 * 2 }, offsets: offsets, beatSeconds: item.beatSeconds),
                      "incorrect timing fails")
    } else {
        runner.expect(false, "tap practice generates a playable rhythm")
    }

    runner.group("Instrument tools")
    runner.near(InstrumentCalculations.intonationCents(open: 110, fretted: 220) ?? .nan, 0, accuracy: 1e-9, "pure octave")
    runner.isNil(InstrumentCalculations.intonationCents(open: 0, fretted: 440), "reject zero open frequency")
    runner.near(InstrumentCalculations.tensionRatio(semitones: 12), 4, accuracy: 1e-9, "octave increases tension fourfold")
    runner.near(InstrumentCalculations.tensionNewtons(massPerMeter: 0.001, scaleMeters: 0.5, hertz: 100) ?? .nan,
                10, accuracy: 1e-9, "absolute tension in newtons")
    runner.equal(InstrumentCalculations.transpose(.c, by: -1), .b, "negative capo offset wraps")
    runner.equal(FifthsKey.all.first?.scale, ["C♭", "D♭", "E♭", "F♭", "G♭", "A♭", "B♭"], "C-flat spelling")
    runner.equal(FifthsKey.all.last?.scale, ["C♯", "D♯", "E♯", "F♯", "G♯", "A♯", "B♯"], "C-sharp spelling")

    var builder = CustomProgression()
    builder.name = "Power chord"
    builder.chords[0].root = .e
    builder.chords[0].quality = .power
    let resolved = try? builder.resolve(tuning: .standardGuitar)
    runner.equal(resolved?.steps.first?.voicing.pitchClasses.count, 2, "power chord has two pitch classes")
    runner.isNil(try? builder.resolve(tuning: .chromatic), "no silent substitution for an unplayable chord")
}
