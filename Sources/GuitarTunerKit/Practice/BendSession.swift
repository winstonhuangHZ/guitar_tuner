import Foundation

public struct BendSession: Codable, Sendable {
    public enum Phase: String, Codable, Sendable { case preparing, ready, bending, holding, releasing, completed }
    public struct Point: Codable, Sendable, Equatable { public var time: Double; public var cents: Double }
    public private(set) var phase: Phase = .preparing
    public var targetCents: Double = 200
    public private(set) var baseFrequency: Double?
    public private(set) var currentCents: Double?
    public private(set) var peakCents: Double?
    public private(set) var reachedTarget = false
    public private(set) var longestHold: Double = 0
    public private(set) var points: [Point] = []
    private var baseline: [Point] = []
    private var candidate: Double?
    private var recent: [Double] = []
    private var lastTime: Double?
    private var holdStart: Double?
    private var releaseStart: Double?
    private var hasMoved = false
    public init() {}
    public var canLock: Bool { phase == .ready && candidate != nil }
    public mutating func reset(target: Double? = nil) {
        let next = target ?? targetCents
        self = BendSession(); targetCents = next
    }
    public mutating func lock() {
        guard canLock, let candidate, !baseline.isEmpty else { return }
        let ordered = baseline.map(\.cents).sorted()
        baseFrequency = candidate * pow(2, ordered[ordered.count / 2] / 1200)
        phase = .bending; recent = []; lastTime = nil; points = []; peakCents = nil
    }
    public mutating func ingest(frequency: Double?, time: Double) {
        ingest(frequency: frequency, time: time, baselineDuration: 0.3, minimumBaselineFrames: 5)
    }

    mutating func ingest(frequency: Double?, time: Double, baselineDuration: Double, minimumBaselineFrames: Int) {
        guard time.isFinite else { return }
        if let lastTime, time <= lastTime { return }
        let gap = lastTime.map { time - $0 > 0.2 } ?? false
        lastTime = time
        guard let frequency, frequency.isFinite, frequency > 0 else {
            currentCents = nil; holdStart = nil; releaseStart = nil; recent = []
            if phase == .holding { phase = .bending }
            if phase == .preparing || phase == .ready { baseline = []; candidate = nil; phase = .preparing }
            return
        }
        if gap { recent = []; holdStart = nil; releaseStart = nil; if phase == .holding { phase = .bending } }
        guard let baseFrequency else {
            if gap { baseline = []; candidate = nil }
            if candidate == nil { candidate = frequency }
            guard let candidate else { return }
            let cents = NoteMath.cents(from: frequency, to: candidate)
            if abs(cents) > 35 { self.candidate = frequency; baseline = []; phase = .preparing; return }
            baseline.append(Point(time: time, cents: cents))
            baseline.removeAll { time - $0.time > 0.6 }
            let values = baseline.map(\.cents)
            phase = baseline.count >= minimumBaselineFrames && (baseline.last!.time - baseline.first!.time) >= baselineDuration && (values.max()! - values.min()!) <= 20 ? .ready : .preparing
            return
        }
        guard phase != .completed else { return }
        let raw = NoteMath.cents(from: frequency, to: baseFrequency)
        guard raw > -150, raw < 700, recent.last.map({ abs(raw - $0) < 180 }) ?? true else {
            currentCents = nil; holdStart = nil; releaseStart = nil; recent = []
            if phase == .holding { phase = .bending }
            return
        }
        recent.append(raw); if recent.count > 3 { recent.removeFirst() }
        let ordered = recent.sorted(); let cents = ordered[ordered.count / 2]
        currentCents = cents; peakCents = max(peakCents ?? cents, cents)
        points.append(Point(time: time, cents: cents))
        if points.count > 2400 { points.removeFirst(points.count - 2400) }
        if cents > 40 { hasMoved = true }
        if abs(cents - targetCents) <= 10 {
            if holdStart == nil { holdStart = time }
            phase = .holding
            longestHold = max(longestHold, time - (holdStart ?? time))
            if longestHold >= 0.5 { reachedTarget = true }
        } else {
            holdStart = nil
            if hasMoved && cents < 35 {
                if releaseStart == nil { releaseStart = time }
                phase = .releasing
                if time - (releaseStart ?? time) >= 0.25 { phase = .completed }
            } else { releaseStart = nil; phase = .bending }
        }
    }
}
