import Foundation
import GuitarTunerKit

func runPracticeReviewChecks(_ runner: CheckRunner) {
    runner.group("Practice review and history")
    let date = Date(timeIntervalSince1970: 0)
    var review = PracticeReview()
    review.record(.incorrect, skill: "A", item: "shape 1", at: date)
    review.record(.assisted, skill: "A", item: "shape 2", at: date)
    review.record(.inconclusive, skill: "A", item: "noise", at: date)
    runner.equal(review.skills["A"]?.attempts, 2, "noise is not a skill attempt")
    runner.equal(review.skills["A"]?.lastItem, "shape 2", "variants retain their identity")
    runner.equal(review.skills["A"]?.unaidedCorrect, 0, "assisted is not independent mastery")
    runner.equal(review.order(["B", "C", "A", "D"], strategy: .smart, at: date), [2, 0, 1, 3],
                 "smart review mixes a due item with normal coverage")
    runner.equal(review.order(["A", "B"], strategy: .explore, at: date), [1, 0], "explore prefers new skills")
    runner.equal(PracticeReview.retryIndex(after: 2, count: 6), 6, "retry follows three intervening questions")
    runner.isNil(PracticeReview.retryIndex(after: 2, count: 5), "short sessions leave retries for later")
    review.record(.correct, skill: "A", item: "shape 2", at: date)
    review.record(.correct, skill: "A", item: "shape 3", at: date)
    runner.equal(review.skills["A"]?.nextReviewAt, date.addingTimeInterval(3 * 86_400), "independent success spaces review")
    let game = GameHistoryEntry(date: date, game: .pitch, configuration: "Fixed 20¢", correct: 4, total: 5,
                                skipped: 1, metrics: ["replays": 2])
    let encoded = try? JSONEncoder().encode(game)
    let decoded = encoded.flatMap { try? JSONDecoder().decode(GameHistoryEntry.self, from: $0) }
    runner.equal(decoded?.metrics["replays"], 2, "game metrics survive export")
    let filtered = HuntRound.positions(openNotes: [64, 59, 55, 50, 45, 40], frets: 2...5,
                                       strings: [0, 2, 5], pitchClasses: [9], octave: 3)
    runner.equal(filtered, [9: [.init(string: 2, fret: 2)]], "Hunt combines fret, physical string, pitch class and octave")
}
