import Foundation
import GuitarTunerKit

/// A synthetic pluck: a short noisy pick attack followed by a decaying harmonic tone,
/// with a quiet room between notes.
private struct PluckSequence {
    var samples: [Float] = []
    /// Sample ranges where the string is actually ringing (the attack plus the body).
    var soundingRanges: [Range<Int>] = []
    var sustainedRanges: [Range<Int>] = []
    var sampleRate: Double = 48_000

    init(
        fundamental: Double,
        plucks: Int,
        sampleRate: Double = 48_000,
        attackSeconds: Double = 0.05,
        ringSeconds: Double = 1.0,
        gapSeconds: Double = 0.35,
        attackAmplitude: Double = 0.19,
        bodyAmplitude: Double = 0.16,
        roomAmplitude: Double = 0.0006,
        seed: UInt64 = 20_260_918
    ) {
        self.sampleRate = sampleRate
        var random = CheckSignals.Random(seed: seed)
        let attackCount = Int(attackSeconds * sampleRate)
        let ringCount = Int(ringSeconds * sampleRate)
        let gapCount = Int(gapSeconds * sampleRate)
        let decay = 3.0

        for _ in 0..<plucks {
            let start = samples.count

            // Pick attack: broadband, no stable pitch — exactly the kind of frame the
            // detector reports as "loud but no frequency".
            for _ in 0..<attackCount {
                samples.append(Float(attackAmplitude * random.nextBipolar()))
            }

            // Body: harmonic tone decaying towards the room level.
            let step = 2 * Double.pi * fundamental / sampleRate
            for index in 0..<ringCount {
                let time = Double(index) / sampleRate
                let envelope = exp(-time * decay)
                var value = 0.0
                for (offset, weight) in [1.0, 0.75, 0.45, 0.28, 0.16].enumerated() {
                    value += weight * sin(step * Double(offset + 1) * Double(index))
                }
                samples.append(Float(bodyAmplitude * envelope * value / 2.6))
            }

            soundingRanges.append(start..<(start + attackCount + ringCount))
            sustainedRanges.append((start + attackCount)..<(start + attackCount + ringCount))

            // Room tone between notes.
            for _ in 0..<gapCount {
                samples.append(Float(roomAmplitude * random.nextBipolar()))
            }
        }
    }
}

/// Runs the real pipeline pieces (detector + adaptive gate + stabiliser) over the
/// sequence, exactly the way `AnalysisPipeline` does, and reports what came out.
private struct GateSimulation {
    struct Result {
        var liveSustainFrames = 0
        var heldSustainFrames = 0
        var silenceFalsePositives = 0
        var silenceFrames = 0
        var frequencies: [Double] = []
        var gateAtEnd: Double = 0
        var floorAtEnd: Double = 0
        var firstPluckDetected = false
        var lastPluckDetected = false
        var soundingFrameCount = 0
    }

    static func run(
        sequence: PluckSequence,
        plucks: Int,
        configuration: PitchDetectionConfiguration = .default
    ) -> Result {
        var result = Result()
        var detector = PitchDetector(configuration: configuration)
        var stabilizer = PitchStabilizer()
        var estimator = NoiseFloorEstimator()

        let windowSize = configuration.liveWindowSize(sampleRate: sequence.sampleRate)
        detector.configuration.analysisWindowSize = windowSize
        let hop = Int((sequence.sampleRate * PitchDetectionConfiguration.liveUpdateInterval).rounded())

        for offset in stride(from: hop, through: sequence.samples.count, by: hop) {
            let start = max(0, offset - windowSize)
            let time = Double(offset) / sequence.sampleRate
            let clarity = stabilizer.isTracking ? configuration.retentionClarity : configuration.minimumClarity
            let analysis = detector.analyze(
                samples: Array(sequence.samples[start..<offset]),
                sampleRate: sequence.sampleRate,
                gate: estimator.gate,
                minimumClarity: clarity
            )
            estimator.update(rms: analysis.rms, isSignalPresent: analysis.frequency != nil)
            let stabilized = stabilizer.process(analysis, at: time)
            let liveFrequency = stabilized.isHeld ? nil : stabilized.frequency

            if let pluck = sequence.sustainedRanges.firstIndex(where: { $0.contains(offset - 1) }) {
                result.soundingFrameCount += 1
                if stabilized.isHeld { result.heldSustainFrames += 1 }
                if let liveFrequency {
                    result.liveSustainFrames += 1
                    result.frequencies.append(liveFrequency)
                    if pluck == 0 { result.firstPluckDetected = true }
                    if pluck == plucks - 1 { result.lastPluckDetected = true }
                }
            }
            // Only score silence when the entire analysis window is outside the pluck.
            if !sequence.soundingRanges.contains(where: { $0.overlaps(start..<offset) }) {
                result.silenceFrames += 1
                if liveFrequency != nil { result.silenceFalsePositives += 1 }
            }
        }

        result.gateAtEnd = estimator.gate
        result.floorAtEnd = estimator.floor
        return result
    }
}

func runAdaptiveGateChecks(_ runner: CheckRunner) {
    runner.group("Adaptive gate")

    // MARK: A loud transient must never raise the gate

    var estimator = NoiseFloorEstimator()
    let restingGate = estimator.gate
    // Simulate the pick attack: loud, broadband, no pitch.
    for _ in 0..<30 {
        estimator.update(rms: 0.12, isSignalPresent: false)
    }
    runner.less(
        estimator.gate,
        restingGate * 4,
        "a loud unpitched attack does not inflate the gate (\(String(format: "%.5f", estimator.gate)) vs quiet \(String(format: "%.5f", restingGate)))"
    )

    // MARK: A steady louder room is still tracked

    estimator = NoiseFloorEstimator()
    for _ in 0..<600 {
        estimator.update(rms: 0.004, isSignalPresent: false)
    }
    runner.greater(
        estimator.gate,
        restingGate * 2,
        "a steady louder room raises the gate over time (\(String(format: "%.5f", estimator.gate)))"
    )
    runner.less(
        estimator.gate,
        estimator.maximumFloor * 1.01,
        "the gate respects its ceiling"
    )

    // MARK: The gate falls back down with the room

    for _ in 0..<200 {
        estimator.update(rms: 0.0004, isSignalPresent: false)
    }
    runner.less(estimator.floor, 0.001, "the floor follows the room down again")

    // Live calibration must keep an independent acquisition and sustain gate.
    // Use the same 50 ms ticks and post-EQ RMS range as the quiet-mic replay.
    var tracker = CalibratedPitchTracker()
    var detector = PitchDetector()
    var random = CheckSignals.Random(seed: 2407)
    var time = 0.0
    func feed(frequency: Double = 0, amplitude: Double = 0) -> StabilizedPitch {
        time += PitchDetectionConfiguration.liveUpdateInterval
        let frame = (0..<4096).map { index in
            Float(amplitude * sin(2 * .pi * frequency * Double(index) / 48_000) + 0.000031 * random.nextBipolar())
        }
        return tracker.process(frame, sampleRate: 48_000, time: time, detector: &detector)
    }
    let room = (0..<24).map { _ in feed() }
    runner.expect(room.allSatisfy { $0.frequency == nil }, "quiet-room calibration does not produce pitch")
    runner.greater(tracker.inputGain, 10, "quiet input is calibrated from measured room level")
    let bursts = (0..<3).map { _ in feed(frequency: 190, amplitude: 0.0003) }
    runner.expect(bursts.allSatisfy { $0.frequency == nil }, "a brief quiet periodic burst cannot acquire")
    _ = feed()
    let weakString = (0..<6).map { _ in feed(frequency: 110, amplitude: 0.00014) }
    runner.near(weakString.last?.frequency ?? 0, 110, accuracy: 1, "a sustained weak guitar pitch acquires")
    let tail = feed(frequency: 110, amplitude: 0.000063)
    runner.expect(!tail.isHeld && tail.frequency != nil, "a coherent decaying tail remains a live reading")
    let wrongString = feed(frequency: 220, amplitude: 0.000063)
    runner.expect(wrongString.isHeld, "the sustain gate cannot switch to another quiet note")

    // MARK: Repeated plucks keep working

    let plucks = 8
    let profile = AnalysisProfile.make(inputMode: .microphone, selection: .default)
    var configuration = PitchDetectionConfiguration.default
    configuration.minFrequency = profile.minFrequency
    configuration.maxFrequency = profile.maxFrequency
    for rate in [44_100.0, 48_000.0] {
        let sequence = PluckSequence(fundamental: 82.4069, plucks: plucks, sampleRate: rate)
        let result = GateSimulation.run(sequence: sequence, plucks: plucks, configuration: configuration)
        let label = "\(Int(rate)) Hz"
        runner.expect(result.firstPluckDetected, "\(label): the first pluck has a live estimate")
        runner.expect(result.lastPluckDetected, "\(label): the eighth pluck has a live estimate")
        runner.less(result.gateAtEnd, 0.01, "\(label): repeated plucks do not drive the gate up")
        let coverage = Double(result.liveSustainFrames) / Double(max(result.soundingFrameCount, 1))
        runner.greater(coverage, 0.7,
            "\(label): live sustain coverage \(result.liveSustainFrames)/\(result.soundingFrameCount), with \(result.heldSustainFrames) held")
        runner.expect(result.silenceFrames > 0, "\(label): includes windows with only room noise")
        runner.equal(result.silenceFalsePositives, 0, "\(label): room noise produces no live pitch")
        let offPitch = result.frequencies.filter { abs(NoteMath.cents(from: $0, to: 82.4069)) > 40 }
        runner.equal(offPitch.count, 0, "\(label): live measurements stay within 40 cents")
    }
}
