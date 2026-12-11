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
    runner.equal(game.target, "D", "correct answer advances immediately")
    game.submit("D", for: first, now: 1)
    runner.equal(game.score, 10, "a duplicate callback cannot answer the next question")
    game.submit("D", for: game.attempt, now: 2)
    runner.equal(game.target, "E", "the third target appears without Continue")
    runner.equal(game.number, 3, "question number advances")
    runner.equal(game.score, 20, "two correct answers earn twenty points")
    runner.equal(game.streak, 2, "two correct answers earn a streak of two")
    runner.equal(game.feedback, "Correct!", "feedback survives the transition")
    game.submit(nil, for: game.attempt, now: 3)
    runner.expect(game.target != "E", "refilling the bag cannot repeat the last target")
    runner.equal(game.streak, 0, "skip ends the streak")

    var seen = Set<String>()
    for _ in targets {
        seen.insert(game.target)
        game.submit(game.target, for: game.attempt, now: 4)
    }
    runner.equal(seen.count, targets.count, "each target appears once before the bag refills")

    game.pause(at: 5)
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
    runner.equal(restarted.remaining, 60, "a timer from an exited round cannot expire the new round")
    runner.equal(restarted.score, 0, "an answer from an exited round cannot score in the new round")
    restarted.tick(161, run: restarted.attempt)
    runner.expect(restarted.finished, "the current round expires at its deadline")
    restarted.submit(restarted.target, for: restarted.attempt, now: 161)
    runner.equal(restarted.score, 0, "answers after expiry cannot score")
}
