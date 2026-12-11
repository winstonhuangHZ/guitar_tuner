import Foundation

public struct PracticeReview: Codable, Sendable {
    public enum Strategy: String, CaseIterable, Identifiable, Sendable {
        case balanced = "Balanced"
        case explore = "Explore"
        case smart = "Smart Review"
        public var id: Self { self }
    }

    public enum Outcome: String, Codable, Sendable {
        case correct, assisted, incorrect, skipped, inconclusive
    }

    public struct Skill: Codable, Sendable {
        public private(set) var attempts = 0
        public private(set) var unaidedCorrect = 0
        public private(set) var assistedCorrect = 0
        public private(set) var incorrect = 0
        public private(set) var skipped = 0
        public private(set) var consecutiveCorrect = 0
        public private(set) var lastSeen: Date?
        public private(set) var lastCorrect: Date?
        public private(set) var nextReviewAt: Date?
        public private(set) var lastItem: String?

        fileprivate mutating func record(_ outcome: Outcome, item: String, at date: Date) {
            guard outcome != .inconclusive else { return }
            attempts += 1
            lastSeen = date
            lastItem = item
            switch outcome {
            case .correct:
                unaidedCorrect += 1
                consecutiveCorrect += 1
                lastCorrect = date
                let days = [1, 3, 7, 14, 30]
                nextReviewAt = date.addingTimeInterval(Double(days[min(consecutiveCorrect - 1, days.count - 1)]) * 86_400)
            case .assisted:
                assistedCorrect += 1
                consecutiveCorrect = 0
                nextReviewAt = date
            case .incorrect:
                incorrect += 1
                consecutiveCorrect = 0
                nextReviewAt = date
            case .skipped:
                skipped += 1
            case .inconclusive:
                break
            }
        }
    }

    public private(set) var skills: [String: Skill] = [:]

    public init() {}

    public mutating func record(_ outcome: Outcome, skill: String, item: String, at date: Date) {
        guard outcome != .inconclusive else { return }
        skills[skill, default: Skill()].record(outcome, item: item, at: date)
    }

    public func order(_ keys: [String], strategy: Strategy, at date: Date) -> [Int] {
        guard strategy != .balanced else { return Array(keys.indices) }
        let new = keys.indices.filter { skills[keys[$0]] == nil }
        if strategy == .explore { return new + keys.indices.filter { skills[keys[$0]] != nil } }
        var seen = Set<String>()
        let due = keys.indices.filter { index in
            guard let deadline = skills[keys[index]]?.nextReviewAt, deadline <= date else { return false }
            return seen.insert(keys[index]).inserted
        }
        let reserved = Set(due)
        let regular = keys.indices.filter { !reserved.contains($0) }
        var result: [Int] = []
        var dueIndex = 0
        var regularIndex = 0
        while regularIndex < regular.count || dueIndex < due.count {
            if dueIndex < due.count && (result.count % 3 == 0 || regularIndex == regular.count) {
                result.append(due[dueIndex])
                dueIndex += 1
            } else {
                result.append(regular[regularIndex])
                regularIndex += 1
            }
        }
        return result
    }

    public static func retryIndex(after index: Int, count: Int) -> Int? {
        let insertion = index + 4
        return insertion <= count ? insertion : nil
    }
}

public struct GameHistoryEntry: Codable, Identifiable, Sendable {
    public enum Game: String, Codable, CaseIterable, Identifiable, Sendable {
        case timeAttack = "Chord Time Attack"
        case hunt = "Fretboard Hunt"
        case pitch = "Pitch Challenge"

        public var id: Self { self }
    }

    public let id: UUID
    public let date: Date
    public let game: Game
    public let configuration: String
    public let correct: Int
    public let total: Int
    public let skipped: Int
    public let metrics: [String: Int]

    public init(id: UUID = UUID(), date: Date = .now, game: Game, configuration: String,
                correct: Int, total: Int, skipped: Int = 0, metrics: [String: Int] = [:]) {
        self.id = id
        self.date = date
        self.game = game
        self.configuration = configuration
        self.correct = correct
        self.total = total
        self.skipped = skipped
        self.metrics = metrics
    }
}
