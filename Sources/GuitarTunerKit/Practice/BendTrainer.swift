import Foundation

/// Applies the trainer's capture policy around the bend measurement session.
public struct BendTrainer: Sendable {
    public enum State: Equatable, Sendable {
        case waitingForMute, armed, acquiring, measuring, complete
    }

    public private(set) var state: State = .waitingForMute
    public private(set) var lastResult: BendSession?
    public private(set) var targetCents: Double
    private var attempt = BendSession()
    private var previousTime: Double?
    private var quietStart: Double?
    private var firstSound: Double?
    private var firstPitch: Double?
    private var firstPitchTime: Double?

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
            if state == .acquiring || state == .armed { waitForMute() }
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
            && reading.rms.isFinite && reading.rms >= 0 && reading.rms < reading.gate * 0.5

        if quiet {
            if quietStart == nil { quietStart = time }
            if state == .acquiring { waitForMute() }
            if state == .measuring { attempt.ingest(frequency: nil, time: time) }
            if time - (quietStart ?? time) >= 0.25, state != .armed {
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
            state = .acquiring
            firstSound = time
            fallthrough
        case .acquiring:
            guard let pitch else {
                if firstPitch != nil || time - (firstSound ?? time) > 0.2 { waitForMute() }
                return nil
            }
            if firstPitch == nil {
                guard time - (firstSound ?? time) <= 0.2 else { waitForMute(); return nil }
                firstPitch = pitch
                firstPitchTime = time
            }
            guard let firstPitch, let firstPitchTime else { return nil }
            let movement = abs(NoteMath.cents(from: pitch, to: firstPitch))
            guard movement <= 20, time - firstPitchTime <= 0.6 else { waitForMute(); return nil }
            attempt.ingest(frequency: pitch, time: time)
            if attempt.canLock, movement <= 8 {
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
        firstSound = nil
        firstPitch = nil
        firstPitchTime = nil
    }
}
