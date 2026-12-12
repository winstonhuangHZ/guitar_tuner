import Foundation

@main struct HistoryPerformance {
    static func main() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = TuningHistoryStore(url: directory.appendingPathComponent("history.json"))
        let seed = (0..<5000).map { TuningSample(timestamp: Double($0), targetID: "string:\($0 % 6)", label: "String", cents: Double($0 % 20)) }
        store.append(contentsOf: seed)
        let sample = seed[0]
        func elapsed(_ operation: () -> Void) -> Double {
            let start = DispatchTime.now().uptimeNanoseconds
            operation()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        }
        let old = (0..<30).map { _ in elapsed { store.append(contentsOf: [sample]) } }
        let worker = AsyncTuningHistory(store: store)
        let ready = DispatchSemaphore(value: 0)
        worker.summary { _ in ready.signal() }
        ready.wait()
        let new = (0..<30).map { _ in elapsed { worker.append(sample) } }
        let done = DispatchSemaphore(value: 0)
        worker.summary { summary in
            precondition(summary.sampleCount == 5000)
            done.signal()
        }
        done.wait()
        Thread.sleep(forTimeInterval: 0.6)
        precondition(store.load().count == 5000)
        worker.clear()
        let cleared = DispatchSemaphore(value: 0)
        worker.summary { summary in
            precondition(summary.isEmpty)
            cleared.signal()
        }
        cleared.wait()
        func report(_ name: String, _ values: [Double]) {
            let sorted = values.sorted()
            print("\(name): median \(String(format: "%.3f", sorted[sorted.count / 2])) ms, max \(String(format: "%.3f", sorted.last!)) ms")
        }
        report("synchronous append", old)
        report("asynchronous enqueue", new)
    }
}
