import Foundation

public enum LearningMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case name = "Name the Chord", shape = "Find the Shape", hear = "Hear the Chord"
    case play = "Play the Chord", switching = "Chord Switching"
    case build = "Build the Chord"
    case memory = "Chord Memory", fretboard = "Fretboard Quiz"
    case sharpFlat = "Sharp or Flat", interval = "Interval Recognition", quality = "Chord Quality"
    case scale = "Scale Recognition", relative = "Relative Pitch", progression = "Progression Recognition"
    case pitchMatch = "Pitch Matching"
    case rhythm = "Rhythm Listening"

    public var id: Self { self }
    public var usesChordInput: Bool { self == .play || self == .switching }
    public var usesMicrophone: Bool { usesChordInput || self == .pitchMatch }
    public var requiresSilenceBeforeAnswer: Bool { self == .switching || self == .pitchMatch }
    public static let games: [Self] = [.name, .shape, .play, .memory, .build, .switching, .fretboard]
    public static let earTraining: [Self] = [.sharpFlat, .interval, .quality, .scale, .relative, .progression, .pitchMatch, .rhythm]
}

/// A sustained chord can match multiple prompts as its quieter notes decay.
/// Require a new attack when two successive targets have nested pitch classes.
public struct ChordAttackGate: Sendable {
    private var target: Set<Int>?
    private var peakRMS = 0.0
    private var troughRMS: Double?

    public init() {}

    public mutating func consume(_ chord: Set<Int>, rms: Double) {
        target = chord
        peakRMS = rms
        troughRMS = nil
    }

    public mutating func allowsAnswer(for chord: Set<Int>, rms: Double) -> Bool {
        guard let target, target.isSubset(of: chord) || chord.isSubset(of: target) else {
            self.target = nil
            return true
        }
        if let troughRMS {
            if rms > 0, rms >= troughRMS * 2 {
                self.target = nil
                return true
            }
            self.troughRMS = min(troughRMS, rms)
        } else {
            peakRMS = max(peakRMS, rms)
            if rms <= peakRMS * 0.65 { troughRMS = rms }
        }
        return false
    }
}

public enum LearningDifficulty: String, CaseIterable, Codable, Sendable {
    case beginner, intermediate, advanced
}

public struct LearningQuestion: Codable, Equatable, Sendable {
    public var prompt: String
    public var diagram: ChordVoicing?
    public var choices: [String]
    public var shapes: [ChordVoicing] = []
    public var correct: Int
    public var explanation: String
    public var audio: [[Double]] = []
    public var beatSeconds = 0.48
    public var targetNote: Double?
    public var timbre: Int?
    public var requiredPitchClasses: Set<Int>?
    public var eventBeats: [Int]?
    public var guitarVoicings: [ChordVoicing?]?
    public var guitarCapo: Int?
    public var tapOffsets: [Int]?
    public var promptKey: String?
    public var promptArguments: [String]?

    public func matchesDetectedChord(_ detection: ChordDetection, capo: Int) -> Bool {
        guard let diagram, !detection.chroma.isSilent, let detected = detection.best else { return false }
        return detected.root == InstrumentCalculations.transpose(diagram.root, by: capo)
            && detected.quality == diagram.quality
    }

    public static func chordReference(_ notes: [Int]) -> Self {
        var item = Self(prompt: "", choices: [], correct: 0, explanation: "",
                        audio: [notes.map(Double.init)])
        item.beatSeconds = 0.8
        return item
    }

    public static func chordReference(_ voicing: ChordVoicing, capo: Int, duration: Double = 0.8) -> Self {
        var item = chordReference(voicing.notes.map { $0.midiNumber + capo })
        item.beatSeconds = duration
        item.guitarVoicings = [voicing]
        item.guitarCapo = capo
        return item
    }

    static func progressionReference(_ progression: Progression, capo: Int, beatSeconds: Double) -> Self {
        var item = Self(prompt: "", choices: [], correct: 0, explanation: "")
        item.audio = progression.steps.map { step in step.voicing.notes.map { Double($0.midiNumber + capo) } }
        item.beatSeconds = beatSeconds
        item.eventBeats = progression.steps.map(\.beats)
        item.guitarVoicings = progression.steps.map(\.voicing)
        item.guitarCapo = capo
        return item
    }

    public func audioDuration(at index: Int) -> Double {
        let beats = eventBeats.flatMap { $0.indices.contains(index) ? $0[index] : nil } ?? 1
        return beatSeconds * Double(beats)
    }

    public var audioDuration: Double {
        audio.indices.reduce(0) { $0 + audioDuration(at: $1) }
    }

    public static func pitchPair(first: Double, second: Double) -> Self {
        var item = Self(prompt: "", choices: [], correct: 0, explanation: "",
                        audio: [[first], [], [second]])
        item.beatSeconds = 0.25
        item.eventBeats = [2, 1, 2]
        return item
    }
}

public enum LearningQuestions {
    public static func offersGuitarChordAudio(for mode: LearningMode, difficulty: LearningDifficulty,
                                             tuning: TuningPreset) -> Bool {
        (mode == .quality || mode == .hear) && difficulty == .beginner
            && tuning.strings.map(\.midiNumber) == TuningPreset.standardGuitar.strings.map(\.midiNumber)
    }

    public static func make(
        mode: LearningMode, difficulty: LearningDifficulty, count: Int,
        tuning: TuningPreset, capo: Int = 0, cents: Double? = nil, intervalStyle: Int = 0,
        chordRange: [ChordChoice]? = nil, mixedChordQuiz: Bool = false, tapRhythm: Bool = false,
        guitarChordAudio: Bool = false, seed: UInt64
    ) -> [LearningQuestion] {
        var rng = SeededRandom(state: seed)
        let level = LearningDifficulty.allCases.firstIndex(of: difficulty) ?? 0
        let names = ["C", "G", "D", "A", "E", "Am", "Em", "Dm"]
        var candidates = ChordLibrary.guitar.filter { names.contains($0.id) || (level > 0 && !$0.quality.isSeventhForLearning) || level == 2 }
        let needsShapes = [.name, .shape, .memory, .build].contains(mode) || mode.usesChordInput
        if let chordRange, needsShapes {
            candidates = chordRange.compactMap { choice in
                ChordVoicingSearch.find(root: choice.root, quality: choice.quality, tuning: tuning, limit: 8)
                    .first { $0.pitchClasses == $0.chordPitchClasses }
            }
        } else if level == 2 && needsShapes {
            for root in NoteName.allCases {
                for quality in [ChordQuality.diminished, .augmented] {
                    candidates += ChordVoicingSearch.find(root: root, quality: quality, tuning: tuning, limit: 1)
                }
            }
        }
        var seen = Set<Set<Int>>()
        let pool: [ChordVoicing] = needsShapes ? candidates.compactMap { candidate in
            let shape = candidate.tuning.strings.map(\.midiNumber) == tuning.strings.map(\.midiNumber)
                ? candidate
                : ChordVoicingSearch.find(root: candidate.root, quality: candidate.quality, tuning: tuning, limit: 1).first
            guard let shape, shape.pitchClasses == shape.chordPitchClasses,
                  seen.insert(shape.pitchClasses).inserted else { return nil }
            return shape
        } : []

        var skillBag: [Int] = []
        var previousSkill: Int?
        func drawSkill(_ count: Int) -> Int {
            if skillBag.isEmpty {
                skillBag = Array(0..<count).shuffled(using: &rng)
                if skillBag.count > 1, skillBag.last == previousSkill {
                    skillBag.swapAt(0, skillBag.count - 1)
                }
            }
            let skill = skillBag.removeLast()
            previousSkill = skill
            return skill
        }

        func question(_ prompt: String, answer: String, options: [String], audio: [[Double]] = []) -> LearningQuestion {
            let wrong = Array(Set(options)).sorted().filter { $0 != answer }.shuffled(using: &rng).prefix(3)
            let choices = ([answer] + wrong).shuffled(using: &rng)
            return LearningQuestion(prompt: prompt, choices: choices, correct: choices.firstIndex(of: answer)!,
                                    explanation: answer, audio: audio)
        }

        let switchingCycle = chordRange == nil
            ? Array(pool.shuffled(using: &rng).prefix(2)) : pool
        var lastTarget: ChordVoicing?
        var shapeBag: [ChordVoicing] = []
        func drawShape() -> ChordVoicing? {
            if shapeBag.isEmpty {
                shapeBag = pool.shuffled(using: &rng)
                if shapeBag.count > 1, shapeBag.last == lastTarget {
                    shapeBag.swapAt(0, shapeBag.count - 1)
                }
            }
            lastTarget = shapeBag.popLast()
            return lastTarget
        }
        func soundingName(_ shape: ChordVoicing) -> String {
            ChordChoice(root: InstrumentCalculations.transpose(shape.root, by: capo),
                        quality: shape.quality).name
        }
        return (0..<max(0, min(count, 20))).compactMap { index in
            if mode.usesChordInput {
                let target: ChordVoicing
                if mode == .switching {
                    guard switchingCycle.count >= 2 else { return nil }
                    target = switchingCycle[index % switchingCycle.count]
                } else {
                    guard let next = drawShape() else { return nil }
                    target = next
                }
                let name = soundingName(target)
                let prompt = capo == 0 ? "Play \(name)" : "Play \(name) · \(target.name) shape"
                var item = LearningQuestion(prompt: prompt, diagram: target, choices: [], correct: 0, explanation: name)
                item.promptKey = capo == 0 ? "Play %@" : "Play %@ · %@ shape"
                item.promptArguments = capo == 0 ? [name] : [name, target.name]
                return item
            }
            if needsShapes {
                guard let target = drawShape() else { return nil }
                let name = soundingName(target)
                if mode == .build {
                    var item = LearningQuestion(prompt: "Build \(name)", choices: [], correct: 0, explanation: name)
                    item.promptKey = "Build %@"
                    item.promptArguments = [name]
                    item.requiredPitchClasses = Set(target.chordPitchClasses.map { ($0 + capo) % 12 })
                    return item
                }
                guard pool.count >= 2 else { return nil }
                let distractors = pool.filter { $0 != target }.shuffled(using: &rng).prefix(3)
                let options = ([target] + Array(distractors)).shuffled(using: &rng)
                if mode == .shape || mode == .memory || (mode == .name && mixedChordQuiz && index % 2 == 1) {
                    var item = LearningQuestion(prompt: mode == .memory ? "Find the shape you memorized" : "Find the shape for \(name)",
                                            diagram: mode == .memory ? target : nil,
                                            choices: options.indices.map { "Shape \($0 + 1)" }, shapes: options,
                                            correct: options.firstIndex(of: target)!, explanation: name)
                    if mode != .memory {
                        item.promptKey = "Find the shape for %@"
                        item.promptArguments = [name]
                    }
                    return item
                }
                var item = question("Name this chord shape", answer: name, options: options.map(soundingName))
                item.diagram = target
                return item
            }

            let root = Double(Int.random(in: 48...66, using: &rng))
            switch mode {
            case .fretboard:
                guard let string = tuning.strings.randomElement(using: &rng) else { return nil }
                let fret = Int.random(in: 0...[4, 8, 12][level], using: &rng)
                let answer = Note(midiNumber: string.midiNumber + fret + capo).name.sharpName
                let position = "string \(tuning.strings.count - string.id), fret \(fret)"
                if Bool.random(using: &rng) {
                    return question(capo == 0 ? "Which note sounds on \(position)?" : "Which note sounds on \(position) relative to the capo?",
                                    answer: answer, options: NoteName.allCases.map(\.sharpName))
                }
                let octave = Note(midiNumber: string.midiNumber + fret + capo)
                let wrongFrets = (0...[4, 8, 12][level]).filter { candidate in
                    Note(midiNumber: string.midiNumber + candidate + capo).name != octave.name
                }
                return question("Find \(octave.description()) on string \(tuning.strings.count - string.id)" +
                                (capo == 0 ? "" : " relative to the capo"),
                                answer: "Fret \(fret)", options: wrongFrets.map { "Fret \($0)" })
            case .sharpFlat:
                let offset = min(50, max(5, cents ?? [50, 20, 5][level])) / 100
                let sharp = Bool.random(using: &rng)
                return question("Is the second note higher or lower?", answer: sharp ? "Sharp" : "Flat",
                                options: ["Sharp", "Flat"], audio: [[root], [root + (sharp ? offset : -offset)]])
            case .interval:
                let intervals = [(3, "Minor third"), (4, "Major third"), (5, "Perfect fourth"), (7, "Perfect fifth")]
                    + (level > 0 ? [(2, "Major second"), (8, "Minor sixth"), (12, "Octave")] : [])
                let (distance, answer) = intervals[drawSkill(intervals.count)]
                let style = intervalStyle == 3 ? Int.random(in: 0...2, using: &rng) : intervalStyle
                let second = root + Double(style == 1 ? -distance : distance)
                var item = question("Identify the interval", answer: answer, options: intervals.map { $0.1 },
                                    audio: style == 2 ? [[root, second]] : [[root], [second]])
                item.explanation = "\(answer) · \(distance) semitones"
                return item
            case .hear, .quality:
                let qualities: [ChordQuality] = [.major, .minor] + (level > 0 ? [.diminished, .augmented] : [])
                    + (level == 2 ? [.sus2, .sus4, .dominantSeventh, .majorSeventh, .minorSeventh] : [])
                let quality = qualities[drawSkill(qualities.count)]
                if guitarChordAudio, offersGuitarChordAudio(for: mode, difficulty: difficulty, tuning: tuning) {
                    // Both choices use strings D–G–B and the same root and fifth frets.
                    let rootFret = Int.random(in: 3...10, using: &rng)
                    let midi = tuning.strings[2].midiNumber + rootFret
                    let shape = ChordVoicing(id: "listening-triad", root: Note(midiNumber: midi).name,
                        quality: quality, tuning: tuning,
                        frets: [nil, nil, rootFret, rootFret - (quality == .major ? 1 : 2), rootFret - 2, nil],
                        baseFret: rootFret - 2)
                    var item = question("Hear the reference root, then identify the chord quality",
                        answer: quality.displayName, options: qualities.map(\.displayName),
                        audio: [[Double(midi + capo)], shape.notes.map { Double($0.midiNumber + capo) }])
                    item.guitarVoicings = [nil, shape]
                    item.guitarCapo = capo
                    return item
                }
                var notes = quality.intervals.map { root + Double($0) }
                // sus2/sus4 become ambiguous under inversion without a reference bass.
                if level > 0 && quality != .sus2 && quality != .sus4 && Bool.random(using: &rng) {
                    notes.append(notes.removeFirst() + 12)
                }
                var item = question("Hear the reference root, then identify the chord quality",
                                    answer: quality.displayName, options: qualities.map(\.displayName),
                                    audio: [[root], notes])
                item.timbre = level > 0 ? Int.random(in: 0...2, using: &rng) : 0
                return item
            case .scale:
                let scales: [GuitarScale] = [.major, .naturalMinor, .majorPentatonic, .minorPentatonic]
                    + (level > 0 ? [.blues, .harmonicMinor, .dorian, .mixolydian] : [])
                    + (level == 2 ? [.wholeTone, .diminished, .melodicMinor] : [])
                let scale = scales[drawSkill(scales.count)]
                let steps = scale.intervals + [12]
                return question("Identify the ascending scale", answer: scale.rawValue, options: scales.map(\.rawValue),
                                audio: steps.map { [root + Double($0)] })
            case .relative:
                let steps = level == 0 ? [0, 4, 7] : level == 1 ? GuitarScale.major.intervals : Array(0..<12)
                let step = steps[drawSkill(steps.count)]
                return question("Hear the tonic, then identify the scale degree", answer: GuitarScale.degree(step),
                                options: steps.map(GuitarScale.degree), audio: [[root], [root + Double(step)]])
            case .progression:
                let templates: [ProgressionTemplate] = [.popFour, .fifties, .twoFiveOne]
                    + (level > 0 ? [.andalusian, .minorPop, .twelveBarBlues] : [])
                    + (level == 2 ? [.canon, .bluesRock] : [])
                let template = templates[drawSkill(templates.count)]
                let audio = template.degrees.map { degree in
                    degree.quality.intervals.map { root + Double(degree.semitones + $0) }
                }
                var item = question("Identify the progression", answer: template.romanNumerals,
                                    options: templates.map(\.romanNumerals), audio: audio)
                item.beatSeconds = 60 / template.defaultTempo
                item.eventBeats = template.degrees.map(\.beats)
                return item
            case .pitchMatch:
                let playable = tuning.strings.flatMap { string in
                    (0...5).map { string.midiNumber + capo + $0 }
                }
                guard let midi = Array(Set(playable)).sorted().randomElement(using: &rng) else { return nil }
                var item = LearningQuestion(prompt: "Play the same pitch you hear", choices: [], correct: 0,
                                            explanation: Note(midiNumber: midi).description(), audio: [[Double(midi)]])
                item.targetNote = Double(midi)
                return item
            case .rhythm:
                if tapRhythm {
                    let patterns = [[0, 1, 3, 5], [0, 2, 4, 5], [0, 1, 2, 5], [0, 2, 3, 5]]
                    let offsets = patterns[drawSkill(patterns.count)]
                    let audio = (0...5).map { offsets.contains($0) ? [72.0] : [] }
                    var item = LearningQuestion(prompt: "Listen, then tap the rhythm", choices: [], correct: 0,
                                                explanation: "Tap positions: " + offsets.map { String($0 + 1) }.joined(separator: ", "),
                                                audio: audio)
                    item.beatSeconds = 0.34
                    item.tapOffsets = offsets
                    return item
                }
                let beats = 2 + drawSkill(3)
                var item = question("How many beats are in each group?", answer: "\(beats)", options: ["2", "3", "4"],
                                    audio: (0..<(beats * 3)).map { [$0.isMultiple(of: beats) ? 84 : 72] })
                item.beatSeconds = 0.36
                return item
            case .name, .shape, .memory, .build, .play, .switching:
                return nil
            }
        }
    }

    private struct SeededRandom: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
            value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
            return value ^ (value >> 31)
        }
    }
}

private extension ChordQuality {
    var isSeventhForLearning: Bool {
        [.majorSeventh, .minorSeventh, .halfDiminished].contains(self)
    }
}
