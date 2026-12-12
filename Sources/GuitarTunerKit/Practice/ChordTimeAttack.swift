import Foundation

public struct ChordTimeAttack {
    public struct Attempt: Equatable {
        fileprivate let run: UUID
        public let number: Int
    }

    private let targets: [String]
    private let shuffle: ([String]) -> [String]
    private var bag: [String] = []
    private var deadline: Double?
    public let id = UUID()

    public private(set) var remaining: Double
    public private(set) var target = ""
    public private(set) var choices: [String] = []
    public private(set) var score = 0
    public private(set) var streak = 0
    public private(set) var longestStreak = 0
    public private(set) var answered = 0
    public private(set) var skipped = 0
    public enum Feedback: Equatable {
        case correct, skipped(answer: String), incorrect(answer: String)
    }

    public private(set) var lastFeedback: Feedback?
    public var feedback: String {
        switch lastFeedback {
        case .correct: "Correct!"
        case .skipped(let answer): "Skipped. Answer: \(answer)."
        case .incorrect(let answer): "Incorrect. Answer: \(answer)."
        case nil: ""
        }
    }
    public private(set) var number = 0
    public var attempt: Attempt { Attempt(run: id, number: number) }
    public var running: Bool { deadline != nil }
    public var showingFeedback: Bool { lastFeedback != nil }
    public var finished: Bool { remaining <= 0 }

    public init?(targets: [String], duration: Int, now: Double,
                 shuffle: @escaping ([String]) -> [String] = { $0.shuffled() }) {
        let unique = Array(Set(targets)).sorted()
        guard unique.count >= 2, duration > 0 else { return nil }
        self.targets = unique
        self.shuffle = shuffle
        remaining = Double(duration)
        deadline = now + remaining
        draw()
    }

    public mutating func tick(_ now: Double, run token: Attempt) {
        guard token == attempt, let deadline else { return }
        remaining = max(0, deadline - now)
        if finished { self.deadline = nil }
    }

    public mutating func pause(at now: Double) {
        tick(now, run: attempt)
        deadline = nil
    }

    public mutating func resume(at now: Double) {
        guard !finished, !running, !showingFeedback else { return }
        deadline = now + remaining
    }

    public mutating func submit(_ answer: String?, for token: Attempt, now: Double) {
        guard token == attempt, running else { return }
        tick(now, run: token)
        guard !finished, answer == nil || choices.contains(answer ?? "") else { return }
        if answer == target {
            score += 10
            streak += 1
            longestStreak = max(streak, longestStreak)
            lastFeedback = .correct
        } else {
            streak = 0
            lastFeedback = answer == nil ? .skipped(answer: target) : .incorrect(answer: target)
        }
        if answer == nil { skipped += 1 }
        answered += 1
        deadline = nil
    }

    public mutating func advanceAfterFeedback(for token: Attempt, now: Double) {
        guard token == attempt, showingFeedback else { return }
        lastFeedback = nil
        draw()
        resume(at: now)
    }

    private mutating func draw() {
        if bag.isEmpty {
            bag = shuffle(targets)
            if bag.last == target { bag.swapAt(0, bag.count - 1) }
        }
        target = bag.removeLast()
        let distractors = shuffle(targets.filter { $0 != target }).prefix(3)
        choices = shuffle([target] + Array(distractors))
        number += 1
    }
}
