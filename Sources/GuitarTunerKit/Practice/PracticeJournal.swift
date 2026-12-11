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

@MainActor
@Observable
public final class PracticeJournal {
    private struct Document: Codable {
        var version = 1
        let sessions: [LearningResult]
    }

    public static let shared = PracticeJournal()
    public private(set) var sessions: [LearningResult] = []
    private let key = "practiceJournal.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let document = try? JSONDecoder().decode(Document.self, from: data), document.version == 1 {
            sessions = document.sessions
        }
    }

    public func record(_ result: LearningResult) {
        sessions.insert(result, at: 0)
        save()
    }

    public func clear() {
        sessions.removeAll()
        save()
    }

    public func exportJSON() -> Data? {
        try? JSONEncoder().encode(Document(sessions: sessions))
    }

    public func exportCSV() -> Data {
        let date = ISO8601DateFormatter()
        let rows = sessions.map { session in
            [session.id.uuidString, date.string(from: session.date), session.mode.rawValue,
             session.difficulty.rawValue, String(session.seconds), String(session.correct),
             String(session.total), String(session.skipped), String(session.uncertain ?? 0), String(session.noSignal ?? 0),
             (session.confirmationTimes ?? []).map { String($0) }.joined(separator: " ")].joined(separator: ",")
        }
        return Data((["id,date,mode,difficulty,active_seconds,correct,total,skipped,uncertain_questions,no_signal_questions,confirmation_seconds"] + rows).joined(separator: "\n").utf8)
    }

    private func save() {
        if let data = exportJSON() { UserDefaults.standard.set(data, forKey: key) }
    }
}
