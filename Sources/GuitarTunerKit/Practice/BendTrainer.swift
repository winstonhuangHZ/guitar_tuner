import Foundation

/// Applies the trainer's capture policy around the bend measurement session.
public struct BendTrainer: Sendable {
    public enum State: Equatable, Sendable {
        case waitingForMute, armed, acquiring, measuring, complete
    }

    public private(set) var state: State = .armed
    public private(set) var lastResult: BendSession?
    public private(set) var targetCents: Double
    private var attempt = BendSession()
    private var previousTime: Double?
    private var quietStart: Double?
    private var firstPitch: Double?
    private var firstPitchTime: Double?
    private var lastValidPitchTime: Double?
    private var baselineFrameCount = 0
    private var discardedAttackPitch = false

    public init(targetCents: Double = 200, lastResult: BendSession? = nil) {
        self.targetCents = targetCents
        self.lastResult = lastResult?.phase == .completed ? lastResult : nil
        attempt.reset(target: targetCents)
    }

    public var display: BendSession {
        if state == .measuring || state == .complete { return attempt }
        return lastResult ?? attempt
    }

    public mutating func reset(target: Double? = nil) {
        self = BendTrainer(targetCents: target ?? targetCents, lastResult: lastResult)
    }

    /// Returns a completed attempt once. Silence can abandon an attempt but cannot complete it.
    public mutating func ingest(_ reading: TunerReading, playback: Bool = false) -> BendSession? {
        let time = reading.timestamp
        guard time.isFinite, previousTime.map({ time > $0 }) ?? true else { return nil }
        let continuous = previousTime.map { time - $0 <= 0.2 } ?? true
        previousTime = time
        if !continuous {
            quietStart = nil
            if state == .acquiring { waitForMute() }
        }
        if playback {
            quietStart = nil
            if state != .complete { waitForMute() }
            return nil
        }

        let valid = !reading.isHeld && reading.clarity >= 0.55 && reading.rms >= reading.gate
        let pitch = valid ? reading.rawFrequency.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } : nil
        // A missing pitch alone can be a tracking dropout. Require positive evidence of quiet.
        let quiet = reading.rawFrequency == nil && reading.gate.isFinite && reading.gate > 0
            && reading.rms.isFinite && reading.rms >= 0 && reading.rms < reading.gate

        if quiet {
            if quietStart == nil { quietStart = time }
            if state == .measuring { attempt.ingest(frequency: nil, time: time) }
            if time - (quietStart ?? time) >= 0.15, state != .armed {
                attempt.reset(target: targetCents)
                state = .armed
                clearAcquisition()
            }
            return nil
        }
        quietStart = nil

        switch state {
        case .waitingForMute, .complete:
            return nil
        case .armed:
            // The pluck transient can be loud before the detector has a usable pitch.
            guard pitch != nil else { return nil }
            state = .acquiring
            fallthrough
        case .acquiring:
            guard let pitch else {
                if let lastValidPitchTime, time - lastValidPitchTime > 0.11 { waitForMute() }
                return nil
            }
            if firstPitch == nil {
                firstPitch = pitch
                firstPitchTime = time
            }
            guard let firstPitch, let firstPitchTime else { return nil }
            guard lastValidPitchTime.map({ time - $0 <= 0.16 }) ?? true else {
                waitForMute()
                return nil
            }
            lastValidPitchTime = time
            let movement = abs(NoteMath.cents(from: pitch, to: firstPitch))
            if movement > 20, baselineFrameCount == 1, !discardedAttackPitch,
               time - firstPitchTime <= 0.16 {
                // A pick attack can yield a single confident pitch at the wrong octave.
                // Replace that provisional sample once, before scoring any bend motion.
                self.firstPitch = pitch
                self.firstPitchTime = time
                discardedAttackPitch = true
                baselineFrameCount = 0
                attempt.reset(target: targetCents)
            } else if movement > 20 || time - firstPitchTime > 0.6 {
                waitForMute()
                return nil
            }
            baselineFrameCount += 1
            attempt.ingest(frequency: pitch, time: time, baselineDuration: 0.14, minimumBaselineFrames: 4)
            if attempt.canLock {
                attempt.lock()
                state = .measuring
                lastResult = nil
                clearAcquisition()
            }
        case .measuring:
            attempt.ingest(frequency: pitch, time: time)
            if attempt.phase == .completed {
                lastResult = attempt
                state = .complete
                return attempt
            }
        }
        return nil
    }

    private mutating func waitForMute() {
        state = .waitingForMute
        attempt.reset(target: targetCents)
        clearAcquisition()
    }

    private mutating func clearAcquisition() {
        firstPitch = nil
        firstPitchTime = nil
        lastValidPitchTime = nil
        baselineFrameCount = 0
        discardedAttackPitch = false
    }
}
