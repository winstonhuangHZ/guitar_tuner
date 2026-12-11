import GuitarTunerKit

func runGameActivityChecks(_ runner: CheckRunner) {
    runner.group("Fretboard Hunt and Pitch Challenge")
    let pitches = [64, 59, 55, 50, 45, 40]
    let positions = HuntRound.positions(openNotes: pitches, frets: 0...5)
    let a: Set<HuntRound.Position> = [
        .init(string: 0, fret: 5), .init(string: 2, fret: 2),
        .init(string: 4, fret: 0), .init(string: 5, fret: 5)
    ]
    runner.equal(positions[9], a, "standard guitar has the four prototype A positions")
    let capo = HuntRound.positions(openNotes: pitches.map { $0 + 2 }, frets: 0...5)
    runner.equal(capo[11], a, "capo transposes the same physical positions")
    var hunt = HuntRound(answers: a, findAll: true)
    hunt.select(.init(string: 0, fret: 0))
    runner.equal(hunt.mistakes, 1, "wrong position counts")
    hunt.select(.init(string: 5, fret: 5))
    hunt.select(.init(string: 5, fret: 5))
    runner.equal(hunt.found.count, 1, "duplicate correct position has no effect")
    runner.expect(!hunt.complete, "Find All remains active while positions are missing")
    for position in a { hunt.select(position) }
    runner.expect(hunt.complete, "Find All completes with all four positions")
    var single = HuntRound(answers: a, findAll: false)
    single.hint()
    runner.expect(single.complete && single.assisted, "Find a Note accepts one position and marks assistance")

    var pitch = PitchChallengeRound()
    runner.equal(pitch.cents, 50, "adaptive play starts at 50 cents")
    pitch.record(correct: true)
    runner.equal(pitch.cents, 50, "one correct answer does not change the level")
    pitch.record(correct: true)
    runner.equal(pitch.cents, 35, "two correct answers advance one level")
    for _ in 0..<12 { pitch.record(correct: true) }
    runner.equal(pitch.cents, 5, "hard boundary is 5 cents")
    pitch.record(correct: false)
    runner.equal(pitch.cents, 10, "a miss returns to the easier level")
    for _ in 0..<12 { pitch.record(correct: false) }
    runner.equal(pitch.cents, 50, "easy boundary is 50 cents")
    var fixed = PitchChallengeRound(fixed: 20)
    fixed.record(correct: false)
    runner.equal(fixed.cents, 20, "fixed mode stays at the selected offset")
}
