import Foundation
import GuitarTunerKit

func runBendSessionChecks(_ runner: CheckRunner) {
    runner.group("Bend trainer")
    var session = BendSession()
    func frequency(_ cents: Double) -> Double { 220 * pow(2, cents / 1200) }
    for index in 0..<10 { session.ingest(frequency: frequency(index % 2 == 0 ? -2 : 2), time: Double(index) * 0.05) }
    runner.expect(session.canLock, "steady starting pitch becomes lockable")
    session.lock()
    runner.equal(session.phase, .bending, "lock starts bend")
    runner.near(session.baseFrequency ?? 0, 220, accuracy: 0.4, "baseline uses stable frames")
    var time = 0.5
    func feed(_ cents: Double, count: Int) {
        for _ in 0..<count { time += 0.05; session.ingest(frequency: frequency(cents), time: time) }
    }
    feed(80, count: 4); feed(160, count: 4); feed(200, count: 3)
    runner.expect(!session.reachedTarget, "passing target is not a hold")
    feed(150, count: 4); feed(200, count: 4)
    time += 0.05; session.ingest(frequency: nil, time: time)
    feed(200, count: 5)
    runner.expect(!session.reachedTarget, "signal gap resets hold")
    feed(200, count: 12)
    runner.expect(session.reachedTarget, "continuous half-second hold succeeds")
    feed(250, count: 5)
    let peak = session.peakCents ?? 0
    feed(200, count: 130)
    runner.near(session.peakCents ?? 0, peak, accuracy: 0.01, "peak survives six seconds")
    feed(120, count: 4); feed(50, count: 4); feed(0, count: 9)
    runner.equal(session.phase, .completed, "release completes attempt")
    let restored = try? JSONDecoder().decode(BendSession.self, from: JSONEncoder().encode(session))
    runner.equal(restored?.phase, .completed, "attempt survives serialization")
    var noisy = BendSession()
    for index in 0..<10 { noisy.ingest(frequency: frequency(index % 2 == 0 ? 0 : 30), time: Double(index) * 0.05) }
    runner.expect(!noisy.canLock, "unstable note cannot lock")
    runner.group("Hands-free bend trainer")
    var trainer = BendTrainer()
    var clock = 1.0
    var completions: [BendSession] = []

    func frame(_ cents: Double? = nil, rms: Double = 0.0001, clarity: Double = 0.85,
               held: Bool = false, playback: Bool = false, count: Int = 1) {
        for _ in 0..<count {
            clock += 0.05
            let reading = TunerReading(rawFrequency: cents.map(frequency), clarity: clarity, rms: rms,
                                       gate: 0.002, isHeld: held, timestamp: clock)
            if let result = trainer.ingest(reading, playback: playback) { completions.append(result) }
        }
    }

    func mute() { frame(count: 8) }
    func pitch(_ cents: Double, count: Int) { frame(cents, rms: 0.02, count: count) }

    runner.equal(trainer.state, .armed, "a new session starts ready to pluck")
    frame(rms: 0.02, count: 6)
    frame(0, rms: 0.02, held: true)
    runner.equal(trainer.state, .armed, "an untracked pluck attack does not require muting")
    pitch(0, count: 3)
    runner.equal(trainer.state, .acquiring, "a pluck needs a stable window")
    frame(rms: 0.018)
    pitch(0, count: 3)
    runner.equal(trainer.state, .measuring, "the first pluck locks despite a brief dropout")
    runner.near(trainer.display.baseFrequency ?? 0, 220, accuracy: 0.01, "auto lock measures baseline")
    pitch(90, count: 4)
    pitch(200, count: 14)
    runner.expect(trainer.display.reachedTarget, "target hold is measured")
    frame(rms: 0.02, count: 12)
    runner.equal(trainer.state, .measuring, "loud dropout is not silence")
    pitch(90, count: 4)
    pitch(0, count: 10)
    runner.equal(completions.count, 1, "release produces one save event")
    pitch(0, count: 18)
    runner.equal(trainer.state, .complete, "returning pitch cannot re-lock")
    runner.equal(completions.count, 1, "completed frames do not produce extra saves")
    frame(rms: 0.0018, count: 5)
    runner.equal(trainer.state, .armed, "a decayed note re-arms even above half the gate")
    runner.equal(trainer.display.phase, .completed, "last result remains visible after silence")
    pitch(0, count: 10)
    runner.equal(trainer.state, .measuring, "same note locks after silence")
    runner.equal(trainer.display.phase, .bending, "new baseline replaces the previous result")
    pitch(80, count: 4)
    pitch(200, count: 14)
    runner.expect(trainer.display.reachedTarget, "second attempt holds before muting")
    mute()
    runner.equal(trainer.state, .armed, "muting before return abandons and re-arms")
    runner.equal(completions.count, 1, "abort produces no save event")

    frame(0, rms: 0.02, clarity: 0.4, count: 10)
    runner.equal(trainer.state, .armed, "low confidence alone does not start acquisition")
    pitch(0, count: 10)
    runner.equal(trainer.state, .measuring, "valid frames after an unclear attack can lock")
    mute()
    frame(0, rms: 0.02, held: true, count: 10)
    runner.equal(trainer.state, .armed, "held readings cannot lock")
    mute()
    for n in 0..<10 { pitch(Double(n) * 12, count: 1) }
    pitch(110, count: 14)
    runner.equal(trainer.state, .waitingForMute, "a moving pitch settling at the top cannot lock")
    mute()
    pitch(0, count: 3)
    frame(rms: 0.018, count: 4)
    pitch(0, count: 14)
    runner.equal(trainer.state, .waitingForMute, "a dropout interrupts baseline acquisition")
    mute()
    frame(0, rms: 0.02, playback: true, count: 14)
    pitch(0, count: 14)
    runner.equal(trainer.state, .waitingForMute, "reference playback and trailing sound cannot lock")
    frame(playback: true, count: 10)
    runner.equal(trainer.state, .waitingForMute, "quiet frames during reference playback do not arm")
    mute()
    pitch(0, count: 3)
    clock += 1
    pitch(0, count: 14)
    runner.equal(trainer.state, .waitingForMute, "an analysis gap cannot become a fresh onset")
    mute()
    for n in 0..<14 { pitch(n.isMultiple(of: 2) ? -13 : 13, count: 1) }
    pitch(0, count: 14)
    runner.equal(trainer.state, .waitingForMute, "noisy pitch cannot turn into an accidental lock")
    mute()
    pitch(0, count: 10)
    mute()
    runner.equal(trainer.state, .armed, "muting before the bend also re-arms")
    runner.equal(completions.count, 1, "the aborted and invalid runs produced no further save events")

    trainer.reset()
    pitch(-1200, count: 1)
    frame(0, rms: 0.02, held: true)
    pitch(0, count: 4)
    runner.equal(trainer.state, .measuring, "an octave error during the attack does not reject the same pluck")
    runner.near(trainer.display.baseFrequency ?? 0, 220, accuracy: 0.01, "the attack error is excluded from the baseline")
}
