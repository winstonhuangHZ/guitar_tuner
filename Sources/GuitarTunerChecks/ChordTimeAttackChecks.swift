import GuitarTunerKit

func runChordTimeAttackChecks(_ runner: CheckRunner) {
    runner.group("Chord Time Attack")
    let targets = ["Am", "D", "E"]
    guard var game = ChordTimeAttack(targets: targets, duration: 30, now: 0,
                                    shuffle: { Array($0.reversed()) }) else {
        runner.expect(false, "three targets can start a game")
        return
    }
    runner.equal(game.target, "Am", "injected first target")
    let first = game.attempt
    game.submit("Am", for: first, now: 1)
    runner.equal(game.target, "Am", "feedback stays with the answered question")
    runner.equal(game.lastFeedback, .correct, "a correct answer is displayed before advancing")
    runner.expect(!game.running && game.showingFeedback, "feedback freezes the countdown")
    game.submit("Am", for: first, now: 1.25)
    game.resume(at: 1.5)
    game.tick(2, run: first)
    runner.equal(game.score, 10, "a duplicate answer cannot score during feedback")
    runner.equal(game.remaining, 29, "ticking or resuming cannot consume time during feedback")
    game.advanceAfterFeedback(for: first, now: 2)
    runner.equal(game.target, "D", "the next target appears after feedback")
    runner.equal(game.lastFeedback, nil, "feedback is cleared for the new question")
    let second = game.attempt
    game.tick(2.5, run: first)
    runner.equal(game.remaining, 29, "a stale tick cannot affect the new question")
    game.submit("D", for: second, now: 3)
    runner.equal(game.remaining, 28, "only time spent answering counts toward the deadline")
    game.advanceAfterFeedback(for: first, now: 4)
    runner.equal(game.attempt, second, "stale feedback cannot advance a later question")
    game.advanceAfterFeedback(for: second, now: 4)
    runner.equal(game.target, "E", "the third target appears after the second answer")
    runner.equal(game.number, 3, "question number advances")
    runner.equal(game.score, 20, "two correct answers earn twenty points")
    runner.equal(game.streak, 2, "two correct answers earn a streak of two")
    let third = game.attempt
    game.submit("Am", for: third, now: 5)
    runner.equal(game.lastFeedback, .incorrect(answer: "E"), "an incorrect choice reveals the answer")
    game.advanceAfterFeedback(for: third, now: 6)
    runner.expect(game.target != "E", "refilling the bag cannot repeat the last target")
    runner.equal(game.streak, 0, "an incorrect answer ends the streak")

    var seen = Set<String>()
    for _ in targets {
        seen.insert(game.target)
        let token = game.attempt
        game.submit(nil, for: token, now: 6)
        runner.expect(game.showingFeedback, "a skip reveals the answer before advancing")
        game.advanceAfterFeedback(for: token, now: 6)
    }
    runner.equal(seen.count, targets.count, "each target appears once before the bag refills")

    game.pause(at: 8)
    game.tick(100, run: game.attempt)
    runner.equal(game.remaining, 25, "paused time does not count")
    game.resume(at: 100)
    game.tick(101, run: game.attempt)
    runner.equal(game.remaining, 24, "resumed clock uses remaining time")

    let old = game.attempt
    guard var restarted = ChordTimeAttack(targets: targets, duration: 60, now: 101) else {
        runner.expect(false, "three targets can restart a game")
        return
    }
    restarted.tick(200, run: old)
    restarted.submit(restarted.target, for: old, now: 102)
    restarted.advanceAfterFeedback(for: old, now: 102)
    runner.equal(restarted.remaining, 60, "a timer from an exited round cannot expire the new round")
    runner.equal(restarted.score, 0, "an answer from an exited round cannot score in the new round")
    restarted.tick(161, run: restarted.attempt)
    runner.expect(restarted.finished, "the current round expires at its deadline")
    restarted.submit(restarted.target, for: restarted.attempt, now: 161)
    runner.equal(restarted.score, 0, "answers after expiry cannot score")
}
