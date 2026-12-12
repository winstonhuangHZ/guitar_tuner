import Foundation

/// Shared by live capture and PCM replay. Calibrates the noise estimator's units from
/// the post-EQ signal, so a quiet microphone need not be treated as a silent microphone.
public struct CalibratedPitchTracker: Sendable {
    public private(set) var noiseFloor: NoiseFloorEstimator
    public private(set) var inputGain: Double = 1
    public private(set) var stabilizer = PitchStabilizer()
    private var quietFrames: [Double] = []
    private var candidate: (hz: Double, first: TimeInterval, last: TimeInterval, count: Int)?

    public init(noiseMultiplier: Double = NoiseFloorEstimator().multiplier) {
        noiseFloor = NoiseFloorEstimator(multiplier: noiseMultiplier)
    }

    public mutating func reset() {
        stabilizer.reset()
        noiseFloor.reset()
        inputGain = 1
        quietFrames.removeAll(keepingCapacity: true)
        candidate = nil
    }

    public mutating func resetPitch() {
        stabilizer.reset()
        candidate = nil
    }

    public mutating func setNoiseMultiplier(_ multiplier: Double) {
        noiseFloor.multiplier = min(max(multiplier, 2), 8)
    }

    public mutating func process(
        _ samples: [Float], sampleRate: Double, time: TimeInterval, detector: inout PitchDetector
    ) -> StabilizedPitch {
        let gate = noiseFloor.gate / inputGain
        let isTracking = stabilizer.isTracking
        let clarity = isTracking ? detector.configuration.retentionClarity : detector.configuration.minimumClarity
        var analysis = detector.analyze(
            samples: samples, sampleRate: sampleRate, gate: gate, minimumClarity: clarity,
            retaining: stabilizer.lastStableFrequency, retentionGate: gate * 0.5
        )
        noiseFloor.update(rms: analysis.rms * inputGain, isSignalPresent: analysis.frequency != nil)
        learnInputScale(from: analysis)
        let historicalMinimumGate = noiseFloor.minimumFloor * noiseFloor.multiplier
        if inputGain > 1, analysis.rms < historicalMinimumGate, let frequency = analysis.frequency,
           stabilizer.lastStableFrequency.map({ abs(NoteMath.cents(from: frequency, to: $0)) > 90 }) ?? true {
            if !confirmQuietPitch(frequency, clarity: analysis.clarity, at: time) {
                analysis.frequency = nil
                analysis.lag = nil
            }
        } else {
            candidate = nil
        }
        return stabilizer.process(analysis, at: time)
    }

    private mutating func confirmQuietPitch(_ hz: Double, clarity: Double, at time: TimeInterval) -> Bool {
        // The added sensitivity is for ringing notes. Short periodic room bursts can
        // clear an RMS threshold, so in the calibrated band require actual persistence.
        guard clarity >= 0.75 else { candidate = nil; return false }
        if let previous = candidate, time >= previous.last, time - previous.last <= 0.11,
           abs(NoteMath.cents(from: hz, to: previous.hz)) <= 40 {
            let count = previous.count + 1
            if count >= 5 && time - previous.first >= 0.18 {
                candidate = nil
                return true
            }
            candidate = (previous.hz, previous.first, time, count)
        } else {
            candidate = (hz, time, time, 1)
        }
        return false
    }

    private mutating func learnInputScale(from analysis: PitchAnalysis) {
        let reference = noiseFloor.minimumFloor
        guard analysis.frequency == nil, analysis.rms.isFinite,
              analysis.rms > 0, analysis.rms < reference else {
            quietFrames.removeAll(keepingCapacity: true)
            return
        }
        quietFrames.append(analysis.rms)
        guard quietFrames.count == 12 else { return }

        let sorted = quietFrames.sorted()
        quietFrames.removeAll(keepingCapacity: true)
        // Ignore isolated low frames and reject groups that include a decaying note
        // or a transient. Only adapt the input scale when several quiet windows agree.
        let typical = sorted[6]
        guard sorted[9] <= sorted[2] * 2, typical < reference else { return }

        let gain = min(reference / typical, 64)
        guard gain > inputGain * 1.25 else { return }
        inputGain = gain
        noiseFloor = NoiseFloorEstimator(
            initialFloor: max(reference, typical * gain),
            multiplier: noiseFloor.multiplier
        )
    }
}
