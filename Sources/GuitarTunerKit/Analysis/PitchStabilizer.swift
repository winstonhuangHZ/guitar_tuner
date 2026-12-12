import Foundation

public struct PitchStabilizerConfiguration: Sendable, Equatable {
    /// Number of frames in the median filter. Odd values keep the window centred.
    public var medianWindow: Int
    /// How long a reading is held after the string decays below the gate.
    public var holdDuration: TimeInterval
    /// A jump larger than this many cents clears the median window instead of
    /// dragging the needle across the scale when the player switches strings.
    public var resetThresholdCents: Double

    public init(
        medianWindow: Int = 5,
        holdDuration: TimeInterval = 1.5,
        resetThresholdCents: Double = 250
    ) {
        self.medianWindow = max(1, medianWindow | 1)
        self.holdDuration = holdDuration
        self.resetThresholdCents = resetThresholdCents
    }

    public static let `default` = PitchStabilizerConfiguration()
}

/// Median-filters the raw detector output and holds the last stable reading briefly so
/// a decaying string does not make the needle snap back to centre.
public struct PitchStabilizer: Sendable {
    public var configuration: PitchStabilizerConfiguration
    private var history: [Double] = []
    private var lastFrequency: Double?
    private var lastUpdate: TimeInterval?
    private var pendingJump: Double?
    private var pendingOnset: (frequency: Double, time: TimeInterval)?
    private var quietCandidate: QuietCandidate?

    private struct QuietCandidate: Sendable {
        let frequency: Double
        let start: TimeInterval
        var last: TimeInterval
        var frames: Int
    }

    public init(configuration: PitchStabilizerConfiguration = .default) {
        self.configuration = configuration
    }

    public var lastStableFrequency: Double? { lastFrequency }

    /// True while a note is being tracked or held — the pipeline uses this to switch the
    /// detector to its lower `retentionClarity` threshold.
    public var isTracking: Bool { lastFrequency != nil }

    public mutating func process(_ analysis: PitchAnalysis, at time: TimeInterval) -> StabilizedPitch {
        guard let frequency = analysis.frequency, frequency.isFinite, frequency > 0 else {
            pendingJump = nil
            pendingOnset = nil
            quietCandidate = nil
            return holdOrClear(analysis: analysis, at: time)
        }

        // Below the old minimum gate, a clearly periodic but brief room sound can
        // look like a note. Let a quiet string through after sustained agreement.
        let isQuiet = analysis.rms < 0.0015
        let followsTrackedPitch = lastFrequency.map {
            abs(NoteMath.cents(from: frequency, to: $0)) <= 45
        } ?? false
        if isQuiet {
            if followsTrackedPitch {
                quietCandidate = nil
                guard analysis.clarity >= 0.65 else { return holdOrClear(analysis: analysis, at: time) }
            } else {
                pendingJump = nil
                guard analysis.clarity >= 0.80 else {
                    quietCandidate = nil
                    return holdOrClear(analysis: analysis, at: time)
                }
                if var candidate = quietCandidate, time >= candidate.last, time - candidate.last <= 0.11,
                   abs(NoteMath.cents(from: frequency, to: candidate.frequency)) <= 25 {
                    candidate.last = time
                    candidate.frames += 1
                    quietCandidate = candidate
                } else {
                    quietCandidate = QuietCandidate(frequency: frequency, start: time, last: time, frames: 1)
                }
                guard let candidate = quietCandidate, candidate.frames >= 5,
                      time - candidate.start >= 0.18 else { return holdOrClear(analysis: analysis, at: time) }
                history.removeAll(keepingCapacity: true)
                quietCandidate = nil
                pendingOnset = nil
                return accept(frequency, analysis: analysis, at: time)
            }
        } else {
            quietCandidate = nil
        }

        // A clean attack can show immediately. A marginal first frame often contains
        // pick noise or a harmonic, so require one nearby reading before showing it.
        if lastFrequency == nil, analysis.clarity < 0.80 {
            let confirmed = pendingOnset.map {
                time >= $0.time && time - $0.time <= 0.12
                    && abs(NoteMath.cents(from: frequency, to: $0.frequency)) <= 35
            } ?? false
            if !confirmed {
                pendingOnset = (frequency, time)
                return holdOrClear(analysis: analysis, at: time)
            }
        }
        pendingOnset = nil

        if let last = lastFrequency,
           abs(NoteMath.cents(from: frequency, to: last)) > configuration.resetThresholdCents {
            if let pendingJump, abs(NoteMath.cents(from: frequency, to: pendingJump)) < 80 {
                history.removeAll(keepingCapacity: true)
                self.pendingJump = nil
            } else {
                pendingJump = frequency
                return holdOrClear(analysis: analysis, at: time)
            }
        } else {
            pendingJump = nil
        }

        return accept(frequency, analysis: analysis, at: time)
    }

    private mutating func accept(_ frequency: Double, analysis: PitchAnalysis, at time: TimeInterval) -> StabilizedPitch {
        history.append(frequency)
        if history.count > configuration.medianWindow {
            history.removeFirst(history.count - configuration.medianWindow)
        }

        let stableFrequency = median(of: history)
        lastFrequency = stableFrequency
        lastUpdate = time

        return StabilizedPitch(
            frequency: stableFrequency,
            rawFrequency: frequency,
            clarity: analysis.clarity,
            analysis: analysis,
            isHeld: false
        )
    }

    public mutating func reset() {
        history.removeAll(keepingCapacity: true)
        lastFrequency = nil
        lastUpdate = nil
        pendingJump = nil
        pendingOnset = nil
        quietCandidate = nil
    }

    private mutating func holdOrClear(analysis: PitchAnalysis, at time: TimeInterval) -> StabilizedPitch {
        let held: Double? = {
            guard let lastFrequency, let lastUpdate else { return nil }
            guard time - lastUpdate <= configuration.holdDuration else { return nil }
            // Gated frames (below RMS) still hold; unclear frames hold for half as long.
            if analysis.isGated { return lastFrequency }
            return time - lastUpdate <= configuration.holdDuration / 2 ? lastFrequency : nil
        }()

        if held == nil {
            history.removeAll(keepingCapacity: true)
            lastFrequency = nil
            lastUpdate = nil
        }

        return StabilizedPitch(
            frequency: held,
            rawFrequency: analysis.frequency,
            clarity: held == nil ? 0 : analysis.clarity,
            analysis: analysis,
            isHeld: held != nil
        )
    }

    private func median(of values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 {
            return sorted[middle]
        }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }
}

/// Output of the stabiliser, before it is matched against a tuning preset.
public struct StabilizedPitch: Sendable, Equatable {
    public var frequency: Double?
    public var rawFrequency: Double?
    public var clarity: Double
    public var analysis: PitchAnalysis
    public var isHeld: Bool

    public init(
        frequency: Double?,
        rawFrequency: Double?,
        clarity: Double,
        analysis: PitchAnalysis,
        isHeld: Bool
    ) {
        self.frequency = frequency
        self.rawFrequency = rawFrequency
        self.clarity = clarity
        self.analysis = analysis
        self.isHeld = isHeld
    }
}
