import Foundation
import Observation

public struct LearningResult: Codable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let mode: LearningMode
    public let difficulty: LearningDifficulty
    public let seconds: Double
    public let correct: Int
    public let total: Int
    public let skipped: Int
    public let uncertain: Int?
    public let noSignal: Int?
    public let confirmationTimes: [Double]?
    public let tuning: TuningPreset?
    public let capo: Int?
    public let review: [LearningQuestion]

    public init(mode: LearningMode, difficulty: LearningDifficulty, seconds: Double,
                correct: Int, total: Int, skipped: Int, review: [LearningQuestion], uncertain: Int = 0, noSignal: Int = 0, confirmationTimes: [Double] = [], tuning: TuningPreset? = nil, capo: Int? = nil) {
        id = UUID()
        date = Date()
        self.mode = mode
        self.difficulty = difficulty
        self.seconds = seconds
        self.correct = correct
        self.total = total
        self.skipped = skipped
        self.tuning = tuning
        self.capo = capo
        self.review = review
        self.uncertain = uncertain
        self.noSignal = noSignal
        self.confirmationTimes = confirmationTimes
    }
}

struct PracticeJournalDocument: Codable {
    let version: Int
    let sessions: [LearningResult]
    let games: [GameHistoryEntry]?
    let review: PracticeReview?

    init(sessions: [LearningResult], games: [GameHistoryEntry], review: PracticeReview) {
        version = 2
        self.sessions = sessions
        self.games = games
        self.review = review
    }

    static func read(_ data: Data) -> Self? {
        guard let document = try? JSONDecoder().decode(Self.self, from: data),
              (1...2).contains(document.version) else { return nil }
        return document
    }
}

@MainActor
@Observable
public final class PracticeJournal {
    public static let shared = PracticeJournal()
    public private(set) var sessions: [LearningResult] = []
    public private(set) var games: [GameHistoryEntry] = []
    public private(set) var review = PracticeReview()
    private let key = "practiceJournal.v2"

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: key) ?? defaults.data(forKey: "practiceJournal.v1"),
           let document = PracticeJournalDocument.read(data) {
            sessions = document.sessions
            games = document.games ?? []
            review = document.review ?? PracticeReview()
        }
    }

    public func record(_ result: LearningResult) {
        sessions.insert(result, at: 0)
        save()
    }

    public func record(_ result: GameHistoryEntry) {
        guard !games.contains(where: { $0.id == result.id }) else { return }
        games.insert(result, at: 0)
        save()
    }

    public func record(_ outcome: PracticeReview.Outcome, skill: String, item: String, at date: Date = .now) {
        guard outcome != .inconclusive else { return }
        review.record(outcome, skill: skill, item: item, at: date)
        save()
    }

    public func resetReview() {
        review = PracticeReview()
        save()
    }

    public func clear() {
        sessions.removeAll()
        games.removeAll()
        review = PracticeReview()
        save()
        for legacyKey in ["practiceJournal.v1", "timeAttack.bestScores",
                          "fretboardHunt.lastResult", "pitchChallenge.lastResult"] {
            UserDefaults.standard.removeObject(forKey: legacyKey)
        }
    }

    public func exportJSON() -> Data? {
        try? JSONEncoder().encode(PracticeJournalDocument(sessions: sessions, games: games, review: review))
    }

    public func exportCSV() -> Data {
        let date = ISO8601DateFormatter()
        let rows = sessions.map { session in
            [session.id.uuidString, date.string(from: session.date), session.mode.rawValue,
             session.difficulty.rawValue, String(session.seconds), String(session.correct),
             String(session.total), String(session.skipped), String(session.uncertain ?? 0), String(session.noSignal ?? 0),
             (session.confirmationTimes ?? []).map { String($0) }.joined(separator: " ")].joined(separator: ",")
        }
        let gameRows = games.map { game in
            [game.id.uuidString, date.string(from: game.date), game.game.rawValue, "", "",
             String(game.correct), String(game.total), String(game.skipped), "", "", ""].joined(separator: ",")
        }
        return Data((["id,date,mode,difficulty,active_seconds,correct,total,skipped,uncertain_questions,no_signal_questions,confirmation_seconds"] + rows + gameRows).joined(separator: "\n").utf8)
    }

    private func save() {
        if let data = exportJSON() { UserDefaults.standard.set(data, forKey: key) }
    }
}
