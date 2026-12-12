import AVFoundation
import Foundation
import GuitarTunerKit

// Offline replay of the same EQ, detector, noise gate, stabilizer, and chord analyzer.
// This exercises the algorithms, not hardware capture, the ring buffer, or UI scheduling.
guard (4...8).contains(CommandLine.arguments.count) else {
    fputs("Usage: GuitarTunerBenchmark AUDIO OUTPUT.csv microphone|pickup [standard|chromatic] [gate-multiplier] [bend|lock:N] [bend-target-cents]\n", stderr)
    exit(2)
}
let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])
guard let inputMode = AudioInputMode(rawValue: CommandLine.arguments[3]) else { fatalError("Invalid input mode") }
let file = try AVAudioFile(forReading: inputURL)
let format = file.processingFormat
let sampleRate = format.sampleRate
let channels = Int(format.channelCount)
let presetName = CommandLine.arguments.count >= 5 ? CommandLine.arguments[4] : "standard"
guard presetName == "standard" || presetName == "chromatic" else { fatalError("Invalid preset") }
var selection = TuningSelection(preset: presetName == "chromatic" ? .chromatic : .standardGuitar)
if CommandLine.arguments.count >= 7 && CommandLine.arguments[6].hasPrefix("lock:") {
    guard presetName == "standard", let index = Int(CommandLine.arguments[6].dropFirst(5)), (0..<6).contains(index) else { fatalError("Invalid locked string") }
    selection.stringSelection = .locked(index)
}
let profile = AnalysisProfile.make(inputMode: inputMode, selection: selection)
let engine = AVAudioEngine()
let player = AVAudioPlayerNode()
let eq = AVAudioUnitEQ(numberOfBands: 2)
engine.attach(player)
engine.attach(eq)
func configure(_ band: AVAudioUnitEQFilterParameters, type: AVAudioUnitEQFilterType, frequency: Double?) {
    guard let frequency else { band.bypass = true; return }
    band.filterType = type; band.frequency = Float(frequency); band.bandwidth = Float(profile.filterBandwidth)
    band.gain = 0; band.bypass = false
}
configure(eq.bands[0], type: .highPass, frequency: profile.highPassFrequency)
configure(eq.bands[1], type: .lowPass, frequency: profile.lowPassFrequency)
engine.connect(player, to: eq, format: format)
engine.connect(eq, to: engine.mainMixerNode, format: format)
try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 2048)
engine.prepare()
try engine.start()
player.scheduleFile(file, at: nil)
player.play()
let renderBuffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 2048)!
var config = PitchDetectionConfiguration.default
config.minFrequency = profile.minFrequency
config.maxFrequency = profile.maxFrequency
config.analysisWindowSize = config.liveWindowSize(sampleRate: sampleRate)
var detector = PitchDetector(configuration: config)
let gateMultiplier = CommandLine.arguments.count >= 6 ? (Double(CommandLine.arguments[5]) ?? -1) : NoiseFloorEstimator().multiplier
guard (2...8).contains(gateMultiplier) else { fatalError("Gate multiplier must be between 2 and 8") }
var gate = NoiseFloorEstimator(multiplier: gateMultiplier)
var calibratedTracker = CalibratedPitchTracker(noiseMultiplier: gateMultiplier)
let historicalGate = ProcessInfo.processInfo.environment["GUITAR_TUNER_BENCHMARK_BASELINE"] == "1"
let runBend = CommandLine.arguments.count >= 7 && CommandLine.arguments[6] == "bend"
var bend = BendSession()
if CommandLine.arguments.count >= 8 {
    guard let target = Double(CommandLine.arguments[7]), (25...400).contains(target) else { fatalError("Invalid bend target") }
    bend.targetCents = target
}
var stabilizer = PitchStabilizer()
var evaluator = TunerEvaluator()
var chromaticEvaluator = TunerEvaluator()
let chromaticSelection = TuningSelection(preset: .chromatic)
let chromaAnalyzer = ChromaAnalyzer()
let chordDetector = ChordDetector()
let windowSize = max(config.analysisWindowSize, SpectrumAnalyzer().windowSize)
let ring = AudioSampleRingBuffer(capacity: max(1 << 16, windowSize * 2), sampleRate: sampleRate)
let interval = Int((sampleRate * PitchDetectionConfiguration.liveUpdateInterval).rounded())
var frames: Int64 = 0
var nextAnalysis = interval
var frameIndex = 0
var snapshot = [Float]()
var sampleBuffer = [Float]()
var output = "time,rms,gate,clarity,raw_hz,stable_hz,held,target_midi,target_cents,in_tune,harmonic_divisor,chromatic_midi,chromatic_cents,chord_analyzed,chord_root,chord_quality,chord_confidence,chord_candidate_score,pitch_processing_ms,chord_processing_ms,chroma,bend_phase,bend_cents,bend_reached,bend_peak,bend_hold\n"
FileManager.default.createFile(atPath: outputURL.path, contents: nil)
let out = try FileHandle(forWritingTo: outputURL)
func write(_ text: String) throws { try out.write(contentsOf: Data(text.utf8)) }
let start = Date()
while frames < file.length {
    let request = AVAudioFrameCount(min(Int64(2048), file.length - frames, Int64(nextAnalysis)))
    let status = try engine.renderOffline(request, to: renderBuffer)
    guard status == .success else { throw NSError(domain: "OfflineAudio", code: Int(status.rawValue)) }
    let count = Int(renderBuffer.frameLength)
    guard count > 0, let data = renderBuffer.floatChannelData else { throw NSError(domain: "EmptyAudio", code: 1) }
    sampleBuffer.removeAll(keepingCapacity: true)
    sampleBuffer.reserveCapacity(count)
    for index in 0..<count {
        var sum: Float = 0
        for channel in 0..<channels { sum += data[channel][index] }
        sampleBuffer.append(sum / Float(channels))
    }
    sampleBuffer.withUnsafeBufferPointer { _ = ring.append($0) }
    frames += Int64(count)
    nextAnalysis -= count
    if nextAnalysis > 0 { continue }
    nextAnalysis = interval
    let n = ring.latest(count: min(windowSize, ring.availableSampleCount), into: &snapshot)
    guard n >= config.minimumSampleCount else { continue }
    let pitchStart = DispatchTime.now().uptimeNanoseconds
    let time = Double(frames) / sampleRate
    let stable: StabilizedPitch
    if historicalGate {
        let analysis = detector.analyze(samples: snapshot, sampleRate: sampleRate, gate: gate.gate,
            minimumClarity: stabilizer.isTracking ? config.retentionClarity : config.minimumClarity)
        gate.update(rms: analysis.rms, isSignalPresent: analysis.frequency != nil)
        stable = stabilizer.process(analysis, at: time)
    } else {
        stable = calibratedTracker.process(snapshot, sampleRate: sampleRate, time: time, detector: &detector)
    }
    let analysis = stable.analysis
    let reading = evaluator.evaluate(stable, selection: selection, timestamp: time)
    let chromaticReading = chromaticEvaluator.evaluate(stable, selection: chromaticSelection, timestamp: time)
    if runBend {
        let valid = !reading.isHeld && reading.clarity >= 0.55 && reading.rms >= reading.gate
        bend.ingest(frequency: valid ? reading.rawFrequency : nil, time: time)
        if bend.canLock && time >= 0.55 { bend.lock() }
    }
    let pitchMilliseconds = Double(DispatchTime.now().uptimeNanoseconds - pitchStart) / 1_000_000
    frameIndex += 1
    let chordStart = DispatchTime.now().uptimeNanoseconds
    var chord = ChordDetection.none
    if frameIndex % 2 == 1 { chord = chordDetector.detect(chromaAnalyzer.analyze(samples: snapshot, sampleRate: sampleRate)) }
    let chordMilliseconds = frameIndex % 2 == 1 ? Double(DispatchTime.now().uptimeNanoseconds - chordStart) / 1_000_000 : nil
    func value(_ x: Double?) -> String { x.map { String(format: "%.6f", $0) } ?? "" }
    let weights = chord.chroma.weights.map { String(format: "%.4f", $0) }.joined(separator: ";")
    var fields: [String] = [value(time), value(analysis.rms), value(analysis.gate), value(analysis.clarity)]
    fields += [value(reading.rawFrequency), value(reading.frequency), reading.isHeld ? "1" : "0"]
    fields += [reading.note.map { String($0.midiNumber) } ?? "", value(reading.cents), reading.isInTune ? "1" : "0"]
    fields += [reading.harmonicDivisor.map { String($0) } ?? "", chromaticReading.note.map { String($0.midiNumber) } ?? "", value(chromaticReading.cents)]
    fields += [frameIndex % 2 == 1 ? "1" : "0", chord.best.map { String($0.root.rawValue) } ?? "", chord.best?.quality.rawValue ?? ""]
    fields += [value(chord.confidence), value(chord.best?.score), value(pitchMilliseconds), value(chordMilliseconds), weights]
    fields += [runBend ? bend.phase.rawValue : "", value(bend.currentCents), runBend ? (bend.reachedTarget ? "1" : "0") : "", value(bend.peakCents), runBend ? value(bend.longestHold) : ""]
    output += fields.joined(separator: ",") + "\n"
    if output.utf8.count > 262144 { try write(output); output = "" }
}
try write(output)
try out.close()
engine.stop()
fputs("Replayed \(inputURL.lastPathComponent): \(String(format: "%.1f", Double(frames) / sampleRate))s, \(frameIndex) frames in \(String(format: "%.1f", Date().timeIntervalSince(start)))s\n", stderr)
