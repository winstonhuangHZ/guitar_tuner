public struct HuntRound {
    public struct Position: Hashable, Sendable {
        public let string: Int
        public let fret: Int

        public init(string: Int, fret: Int) {
            self.string = string
            self.fret = fret
        }
    }

    public static func positions(openNotes: [Int], frets: ClosedRange<Int>, strings: Set<Int>? = nil, pitchClasses: Set<Int>? = nil, octave: Int? = nil) -> [Int: Set<Position>] {
        var result: [Int: Set<Position>] = [:]
        for (string, midi) in openNotes.enumerated() where strings?.contains(string) != false {
            for fret in frets {
                let sounding = midi + fret
                let pitch = (sounding % 12 + 12) % 12
                guard pitchClasses?.contains(pitch) != false,
                      octave == nil || sounding / 12 - 1 == octave else { continue }
                result[pitch, default: []].insert(Position(string: string, fret: fret))
            }
        }
        return result
    }

    public let answers: Set<Position>
    public let findAll: Bool
    public private(set) var found: Set<Position> = []
    public private(set) var mistakes = 0
    public private(set) var lastMistake: Position?
    public private(set) var assisted = false

    public init(answers: Set<Position>, findAll: Bool) {
        self.answers = answers
        self.findAll = findAll
    }

    public var complete: Bool { findAll ? found == answers : !found.isEmpty }

    public mutating func select(_ position: Position) {
        guard !complete, !found.contains(position) else { return }
        lastMistake = nil
        if answers.contains(position) { found.insert(position) }
        else {
            mistakes += 1
            lastMistake = position
        }
    }

    public mutating func hint() {
        guard let position = answers.subtracting(found).min(by: {
            ($0.string, $0.fret) < ($1.string, $1.fret)
        }), !complete else { return }
        assisted = true
        select(position)
    }
}

public struct PitchChallengeRound {
    public static let offsets = [50, 35, 20, 10, 5]
    public private(set) var level: Int
    private var consecutive = 0
    private let adaptive: Bool
    public var cents: Int { Self.offsets[level] }

    public init(fixed: Int? = nil) {
        adaptive = fixed == nil
        level = Self.offsets.firstIndex(of: fixed ?? 50) ?? 0
    }

    public mutating func record(correct: Bool) {
        guard adaptive else { return }
        if !correct {
            consecutive = 0
            level = max(0, level - 1)
        } else {
            consecutive += 1
            if consecutive == 2 {
                consecutive = 0
                level = min(Self.offsets.count - 1, level + 1)
            }
        }
    }
}
