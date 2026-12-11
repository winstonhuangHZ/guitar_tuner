import Foundation

public enum LearningMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case name = "Name the Chord", shape = "Find the Shape", hear = "Hear the Chord"
    case play = "Play the Chord", switching = "Chord Switching"
    case memory = "Chord Memory", fretboard = "Fretboard Quiz"
    case sharpFlat = "Sharp or Flat", interval = "Interval Recognition", quality = "Chord Quality"
    case scale = "Scale Recognition", relative = "Relative Pitch", progression = "Progression Recognition"
    case pitchMatch = "Pitch Matching"
    case rhythm = "Rhythm Listening"

    public var id: Self { self }
    public var usesChordInput: Bool { self == .play || self == .switching }
    public var usesMicrophone: Bool { usesChordInput || self == .pitchMatch }
    public static let games: [Self] = [.name, .shape, .hear, .play, .memory, .switching, .fretboard]
    public static let earTraining: [Self] = [.sharpFlat, .interval, .quality, .scale, .relative, .progression, .pitchMatch, .rhythm]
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

    public static func pitchPair(_ notes: [Double]) -> Self {
        Self(prompt: "", choices: [], correct: 0, explanation: "", audio: notes.map { [$0] })
    }
}

public enum LearningQuestions {
    public static func make(
        mode: LearningMode, difficulty: LearningDifficulty, count: Int,
        tuning: TuningPreset, capo: Int = 0, cents: Double? = nil, intervalStyle: Int = 0,
        chordRange: [ChordChoice]? = nil, seed: UInt64
    ) -> [LearningQuestion] {
        var rng = SeededRandom(state: seed)
        let level = LearningDifficulty.allCases.firstIndex(of: difficulty) ?? 0
        let names = ["C", "G", "D", "A", "E", "Am", "Em", "Dm"]
        var candidates = ChordLibrary.guitar.filter { names.contains($0.id) || (level > 0 && !$0.quality.isSeventhForLearning) || level == 2 }
        let needsShapes = [.name, .shape, .memory].contains(mode) || mode.usesChordInput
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

        func question(_ prompt: String, answer: String, options: [String], audio: [[Double]] = []) -> LearningQuestion {
            let wrong = Array(Set(options)).sorted().filter { $0 != answer }.shuffled(using: &rng).prefix(3)
            let choices = ([answer] + wrong).shuffled(using: &rng)
            return LearningQuestion(prompt: prompt, choices: choices, correct: choices.firstIndex(of: answer)!,
                                    explanation: answer, audio: audio)
        }

        let switchingPair = Array(pool.shuffled(using: &rng).prefix(2))
        var lastPlayedTarget: ChordVoicing?
        return (0..<max(0, min(count, 20))).compactMap { index in
            if mode.usesChordInput {
                guard switchingPair.count == 2,
                      let randomTarget = pool.filter({ $0 != lastPlayedTarget }).randomElement(using: &rng) else { return nil }
                let target = mode == .switching ? switchingPair[index % 2] : randomTarget
                lastPlayedTarget = target
                return LearningQuestion(prompt: "Play \(target.name)", diagram: target, choices: [], correct: 0, explanation: target.name)
            }
            if needsShapes {
                let choices = Array(pool.shuffled(using: &rng).prefix(4))
                guard choices.count == 4, let target = choices.randomElement(using: &rng) else { return nil }
                if mode == .shape {
                    return LearningQuestion(prompt: "Find the shape for \(target.name)", choices: choices.indices.map { "Shape \($0 + 1)" },
                                            shapes: choices, correct: choices.firstIndex(of: target)!, explanation: target.name)
                }
                var item = question("Name this chord shape", answer: target.name, options: choices.map(\.name))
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
                let (distance, answer) = intervals.randomElement(using: &rng)!
                let second = root + Double(intervalStyle == 1 ? -distance : distance)
                return question("Identify the interval", answer: answer, options: intervals.map { $0.1 },
                                audio: intervalStyle == 2 ? [[root, second]] : [[root], [second]])
            case .hear, .quality:
                let qualities: [ChordQuality] = [.major, .minor] + (level > 0 ? [.diminished, .augmented] : [])
                    + (level == 2 ? [.sus2, .sus4, .dominantSeventh, .majorSeventh, .minorSeventh] : [])
                let quality = qualities.randomElement(using: &rng)!
                var notes = quality.intervals.map { root + Double($0) }
                // sus2/sus4 become ambiguous under inversion without a reference bass.
                if level > 0 && quality != .sus2 && quality != .sus4 && Bool.random(using: &rng) {
                    notes.append(notes.removeFirst() + 12)
                }
                var item = question("Identify the chord quality", answer: quality.displayName,
                                    options: qualities.map(\.displayName), audio: [notes])
                item.timbre = level > 0 ? Int.random(in: 0...2, using: &rng) : 0
                return item
            case .scale:
                let scales = [("Major", [0, 2, 4, 5, 7, 9, 11, 12]), ("Natural minor", [0, 2, 3, 5, 7, 8, 10, 12]),
                              ("Major pentatonic", [0, 2, 4, 7, 9, 12]), ("Minor pentatonic", [0, 3, 5, 7, 10, 12]),
                              ("Blues", [0, 3, 5, 6, 7, 10, 12]), ("Dorian", [0, 2, 3, 5, 7, 9, 10, 12])]
                let (answer, steps) = scales.randomElement(using: &rng)!
                return question("Identify the scale", answer: answer, options: scales.map { $0.0 },
                                audio: steps.map { [root + Double($0)] })
            case .relative:
                let degrees = [(0, "1"), (2, "2"), (4, "3"), (5, "4"), (7, "5"), (9, "6"), (11, "7")]
                let (step, answer) = degrees.randomElement(using: &rng)!
                return question("The first note is the tonic. Which major-scale degree follows?", answer: answer,
                                options: degrees.map { $0.1 }, audio: [[root], [root + Double(step)]])
            case .progression:
                let progressions = [("I–IV–V–I", [0, 5, 7, 0]), ("I–V–vi–IV", [0, 7, 9, 5]),
                                    ("I–vi–IV–V", [0, 9, 5, 7]), ("I–ii–V–I", [0, 2, 7, 0])]
                let (answer, steps) = progressions.randomElement(using: &rng)!
                let audio = steps.map { step in [0, step == 9 || step == 2 ? 3 : 4, 7].map { root + Double(step + $0) } }
                return question("Identify the progression. The first chord is I.", answer: answer,
                                options: progressions.map { $0.0 }, audio: audio)
            case .pitchMatch:
                var item = LearningQuestion(prompt: "Play the same pitch you hear", choices: [], correct: 0,
                                            explanation: Note(midiNumber: Int(root)).description(), audio: [[root]])
                item.targetNote = root
                return item
            case .rhythm:
                let beats = Int.random(in: 2...4, using: &rng)
                var item = question("How many beats are in each group?", answer: "\(beats)", options: ["2", "3", "4"],
                                    audio: (0..<(beats * 3)).map { [$0.isMultiple(of: beats) ? 84 : 72] })
                item.beatSeconds = 0.36
                return item
            case .name, .shape, .memory, .play, .switching:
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
