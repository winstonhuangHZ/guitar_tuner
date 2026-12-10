import Foundation
import GuitarTunerKit

private func ramp(_ range: Range<Int>) -> [Float] {
    range.map { Float($0) }
}

private func append(_ samples: [Float], to buffer: AudioSampleRingBuffer) {
    _ = samples.withUnsafeBufferPointer { buffer.append($0) }
}

func runRingBufferChecks(_ runner: CheckRunner) {
    runner.group("Sample ring buffer")

    let buffer = AudioSampleRingBuffer(capacity: 4096)
    append(ramp(0..<1000), to: buffer)
    var destination: [Float] = []
    runner.equal(buffer.latest(count: 1000, into: &destination), 1000, "reads back every sample")
    runner.equal(destination, ramp(0..<1000), "chronological order")

    let wrapping = AudioSampleRingBuffer(capacity: 1024)
    append(ramp(0..<1500), to: wrapping)
    runner.equal(wrapping.latest(count: 100, into: &destination), 100, "wrap-around read")
    runner.equal(destination, ramp(1400..<1500), "newest samples survive the wrap")
    runner.equal(wrapping.availableSampleCount, 1024, "buffer fills to capacity")

    // Large blocks must retain their suffix without writing beyond storage, including
    // when the write pointer was already wrapped away from the start.
    let oversized = AudioSampleRingBuffer(capacity: 1024)
    append(ramp(0..<333), to: oversized)
    append(ramp(333..<4433), to: oversized)
    runner.equal(oversized.latest(count: 1024, into: &destination), 1024, "oversized write fills ring")
    runner.equal(destination, ramp(3409..<4433), "oversized write keeps newest capacity samples")
    append(ramp(4433..<4500), to: oversized)
    _ = oversized.latest(count: 1024, into: &destination)
    runner.equal(destination, ramp(3476..<4500), "subsequent write follows oversized block")

    let small = AudioSampleRingBuffer(capacity: 4096)
    append(ramp(0..<10), to: small)
    runner.equal(small.latest(count: 1000, into: &destination), 10, "reads what exists")
    runner.equal(destination, ramp(0..<10), "short buffer contents")

    let boundary = AudioSampleRingBuffer(capacity: 1024)
    append(ramp(0..<1024), to: boundary)
    append(ramp(1024..<1040), to: boundary)
    runner.equal(boundary.latest(count: 64, into: &destination), 64, "read across the wrap boundary")
    runner.equal(destination, ramp(976..<1040), "wrap boundary contents")

    let empty = AudioSampleRingBuffer(capacity: 4096)
    var emptyDestination: [Float] = []
    runner.equal(empty.latest(count: 512, into: &emptyDestination), 0, "empty buffer returns nothing")
    runner.expect(emptyDestination.isEmpty, "empty buffer leaves the destination empty")

    let resettable = AudioSampleRingBuffer(capacity: 4096, sampleRate: 44_100)
    append(ramp(0..<2000), to: resettable)
    resettable.reset(sampleRate: 48_000)
    runner.equal(resettable.availableSampleCount, 0, "reset clears samples")
    runner.near(resettable.sampleRate, 48_000, accuracy: 0, "reset stores the new sample rate")
    runner.equal(resettable.latest(count: 256, into: &destination), 0, "nothing to read after reset")

    // The destination buffer is reused, not reallocated, when the length matches.
    let reuse = AudioSampleRingBuffer(capacity: 4096)
    append(ramp(0..<512), to: reuse)
    var reused = [Float](repeating: -1, count: 512)
    _ = reuse.latest(count: 512, into: &reused)
    runner.equal(reused.count, 512, "destination buffer length is kept")
    runner.equal(reused[511], 511, "destination buffer contents")
}

private final class RingStressStats: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var snapshots = 0
    private(set) var invalidSnapshots = 0
    private(set) var snapshotsWhileWriting = 0
    private var writerFinished = false
    func finishWriter() { lock.lock(); writerFinished = true; lock.unlock() }
    func record(_ valid: Bool) {
        lock.lock(); defer { lock.unlock() }
        snapshots += 1
        if !writerFinished { snapshotsWhileWriting += 1 }
        if !valid { invalidSnapshots += 1 }
    }
}

func runRingConcurrencyChecks(_ runner: CheckRunner) {
    runner.group("Ring buffer concurrency")
    let ring = AudioSampleRingBuffer(capacity: 1024)
    let stats = RingStressStats()
    let group = DispatchGroup()
    let start = DispatchSemaphore(value: 0)
    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        start.wait()
        for block in 0..<12_000 {
            let samples = (0..<64).map { Float(block * 64 + $0) }
            samples.withUnsafeBufferPointer { _ = ring.append($0) }
        }
        stats.finishWriter()
        group.leave()
    }
    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        start.wait()
        var samples: [Float] = []
        for _ in 0..<12_000 {
            _ = ring.latest(count: 1024, into: &samples)
            guard samples.count > 1 else { continue }
            let valid = zip(samples, samples.dropFirst()).allSatisfy { $0 < $1 }
            stats.record(valid)
        }
        group.leave()
    }
    start.signal(); start.signal()
    group.wait()
    runner.greater(stats.snapshotsWhileWriting, 0, "reader observed data while writer was active")
    runner.greater(stats.snapshots, 0, "concurrent reader observed data")
    runner.equal(stats.invalidSnapshots, 0, "snapshots preserve chronological order while writes may drop")
}
