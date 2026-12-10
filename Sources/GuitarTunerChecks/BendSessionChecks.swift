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
}
