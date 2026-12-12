import Foundation
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

/// Serializes history operations away from the UI and keeps a single in-memory copy.
final class AsyncTuningHistory: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.guitartuner.history", qos: .utility)
    private let store: TuningHistoryStore
    private var samples: [TuningSample]?
    private var pendingWrite: DispatchWorkItem?
    private var lifecycleObserver: NSObjectProtocol?

    init(store: TuningHistoryStore) {
        self.store = store
        #if os(macOS)
        let notification = NSApplication.willTerminateNotification
        #elseif os(iOS)
        let notification = UIApplication.didEnterBackgroundNotification
        #endif
        #if os(macOS) || os(iOS)
        lifecycleObserver = NotificationCenter.default.addObserver(forName: notification, object: nil, queue: nil) { [weak self] _ in
            self?.flush()
        }
        #endif
    }

    deinit {
        if let lifecycleObserver { NotificationCenter.default.removeObserver(lifecycleObserver) }
    }

    private func flush() {
        queue.sync {
            guard pendingWrite != nil else { return }
            pendingWrite?.cancel()
            pendingWrite = nil
            if let samples { store.save(samples) }
        }
    }

    private func loaded() -> [TuningSample] {
        if let samples { return samples }
        let result = store.load()
        samples = result
        return result
    }

    func append(_ sample: TuningSample) {
        queue.async {
            var values = self.loaded()
            values.append(sample)
            if values.count > self.store.maximumSamples {
                values.removeFirst(values.count - self.store.maximumSamples)
            }
            self.samples = values
            self.pendingWrite?.cancel()
            let work = DispatchWorkItem { [self] in
                if let samples { store.save(samples) }
                pendingWrite = nil
            }
            self.pendingWrite = work
            self.queue.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }

    func summary(_ completion: @escaping @Sendable (TuningHistorySummary) -> Void) {
        queue.async {
            completion(self.store.summary(samples: self.loaded()))
        }
    }

    func clear() {
        queue.async {
            self.pendingWrite?.cancel()
            self.pendingWrite = nil
            self.samples = []
            self.store.clear()
        }
    }
}
