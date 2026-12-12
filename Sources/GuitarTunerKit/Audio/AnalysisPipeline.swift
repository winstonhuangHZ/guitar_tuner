import Foundation

/// Owns the audio-analysis loop: it pulls the newest samples out of the ring buffer,
/// runs the detector on a private serial queue and hands finished readings to the UI.
///
/// Everything below runs off the main actor; only `onReading` hops back.
final class AnalysisPipeline: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.guitartuner.analysis", qos: .userInitiated)
    private let ringBuffer: AudioSampleRingBuffer
    private let updateInterval: TimeInterval

    private var detector: PitchDetector
    private var pitchTracker = CalibratedPitchTracker()
    private var evaluator: TunerEvaluator
    private let spectrumAnalyzer = SpectrumAnalyzer()
    private let chromaAnalyzer = ChromaAnalyzer()
    private var selection: TuningSelection
    private var window: [Float] = []
    private var chromaWindow: [Float] = []
    private var frameIndex = 0
    private var showsSpectrum = true
    private var analyzesChroma = true

    #if canImport(AVFoundation)
    private var rawLevelProbe: InputLevelProbe?
    private var filteredLevelProbe: InputLevelProbe?

    func setLevelProbes(raw: InputLevelProbe?, filtered: InputLevelProbe?) {
        queue.async { [weak self] in
            self?.rawLevelProbe = raw
            self?.filteredLevelProbe = filtered
        }
    }
    #endif

    private var timer: DispatchSourceTimer?
    private var isRunning = false

    /// Called on an arbitrary thread for every finished frame.
    var onReading: (@Sendable (TunerReading) -> Void)?
    /// Called on an arbitrary thread for every analysed spectrum frame.
    var onSpectrum: (@Sendable (SpectrumSnapshot) -> Void)?
    /// Called on an arbitrary thread for every analysed chroma frame.
    var onChroma: (@Sendable (ChromaProfile) -> Void)?

    init(
        ringBuffer: AudioSampleRingBuffer,
        selection: TuningSelection,
        updateInterval: TimeInterval = PitchDetectionConfiguration.liveUpdateInterval
    ) {
        self.ringBuffer = ringBuffer
        self.selection = selection
        self.updateInterval = max(0.02, updateInterval)
        self.detector = PitchDetector()
        self.evaluator = TunerEvaluator()
        updateProfileLocked(AnalysisProfile.make(inputMode: .microphone, selection: selection))
    }

    deinit {
        timer?.cancel()
    }

    // MARK: - Lifecycle

    func start() {
        queue.async { [weak self] in
            guard let self, !self.isRunning else { return }
            self.isRunning = true
            let interval = self.updateInterval
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(4))
            timer.setEventHandler { [weak self] in
                self?.tick()
            }
            self.timer = timer
            timer.resume()
            TunerLog.trace("analysis loop started (\(Int(1 / interval)) Hz)")
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.timer?.cancel()
            self.timer = nil
            self.isRunning = false
            self.resetLocked()
        }
    }

    // MARK: - Configuration

    func update(selection: TuningSelection, profile: AnalysisProfile) {
        queue.async { [weak self] in
            guard let self else { return }
            let presetChanged = self.selection.preset != selection.preset
            let referenceChanged = self.selection.referencePitch != selection.referencePitch
            self.selection = selection
            self.chromaAnalyzer.configure(
                for: selection.preset,
                capoFret: selection.capoFret,
                referencePitch: selection.referencePitch
            )
            if presetChanged || referenceChanged {
                self.evaluator.reset()
                self.pitchTracker.resetPitch()
            }
            self.updateProfileLocked(profile)
        }
    }

    func setWorkload(spectrum: Bool, chroma: Bool) {
        queue.async { [weak self] in
            self?.showsSpectrum = spectrum
            self?.analyzesChroma = chroma
        }
    }

    func setNoiseGateMultiplier(_ multiplier: Double) {
        queue.async { [weak self] in
            self?.pitchTracker.setNoiseMultiplier(multiplier)
        }
    }

    /// Keeps the spectrum display centred on the band that matters for this tuning.
    func updateSpectrumFrequencyRange(min: Double, max: Double) {
        queue.async { [weak self] in
            self?.spectrumAnalyzer.setFrequencyRange(min: min, max: max)
        }
    }

    func reset() {
        queue.async { [weak self] in
            self?.resetLocked()
        }
    }

    private func updateProfileLocked(_ profile: AnalysisProfile) {
        var configuration = detector.configuration
        configuration.minFrequency = profile.minFrequency
        configuration.maxFrequency = profile.maxFrequency
        detector.configuration = configuration
    }

    private func resetLocked() {
        pitchTracker.reset()
        evaluator.reset()
    }

    // MARK: - Loop

    private func tick() {
        let sampleRate = ringBuffer.sampleRate
        let available = ringBuffer.availableSampleCount
        guard sampleRate > 0, available > 0 else { return }

        updateAnalysisWindow(sampleRate: sampleRate)
        let requested = min(max(detector.configuration.analysisWindowSize, showsSpectrum ? spectrumAnalyzer.windowSize : 0), available)
        let count = ringBuffer.latest(count: requested, into: &window)
        guard count >= detector.configuration.minimumSampleCount else { return }

        let frame = window
        let now = Date.timeIntervalSinceReferenceDate
        let stabilized = pitchTracker.process(frame, sampleRate: sampleRate, time: now, detector: &detector)
        let analysis = stabilized.analysis

        frameIndex += 1
        if frameIndex == 1 || frameIndex % 100 == 0 {
            TunerLog.trace(
                "frame \(frameIndex): \(count) samples, rms \(String(format: "%.4f", analysis.rms))"
                    + ", clarity \(String(format: "%.2f", analysis.clarity))"
                    + ", pitch \(analysis.frequency.map { String(format: "%.1f Hz", $0) } ?? "—")"
            )
        }

        let reading = evaluator.evaluate(stabilized, selection: selection, timestamp: now)
        onReading?(reading)
        #if canImport(AVFoundation)
        if let rawLevelProbe, let filteredLevelProbe, frameIndex.isMultiple(of: 4) {
            let stringID: Int?
            if case let .string(string) = reading.target?.kind { stringID = string.id }
            else { stringID = nil }
            TunerLog.trace("input levels t=\(now) raw=\(rawLevelProbe.drain()) eq=\(filteredLevelProbe.drain()) "
                + "ringRMS=\(analysis.rms) ringPeak=\(frame.reduce(Float.zero) { max($0, abs($1)) }) samples=\(count) "
                + "floor=\(pitchTracker.noiseFloor.floor / pitchTracker.inputGain) gain=\(pitchTracker.inputGain) gate=\(analysis.gate) rawHz=\(analysis.frequency ?? 0) "
                + "stableHz=\(reading.frequency ?? 0) targetMIDI=\(reading.target?.note.midiNumber ?? -1) "
                + "stringID=\(stringID ?? -1) cents=\(reading.cents ?? .nan) held=\(reading.isHeld)")
        }
        #endif


        // The spectrum is a display element: 5 Hz reduces FFT and redraw cost
        // well below the detector's.
        if showsSpectrum, let onSpectrum, frameIndex % 4 == 0 {
            onSpectrum(spectrumAnalyzer.analyze(samples: frame, sampleRate: sampleRate))
        }
        if analyzesChroma, let onChroma, frameIndex % 2 == 1 {
            let chromaCount = min(chromaAnalyzer.maximumWindowSize, available)
            if ringBuffer.latest(count: chromaCount, into: &chromaWindow) >= 1024 {
                onChroma(chromaAnalyzer.analyze(samples: chromaWindow, sampleRate: sampleRate))
            }
        }
    }

    /// Low tunings need a longer window to see enough periods: 8-string F♯1 (23 Hz) has a
    /// 43 ms period, so four periods already need ~170 ms — twice the default 4096-sample
    /// window at 48 kHz. The window grows with the tuning and stays where it is otherwise.
    private func updateAnalysisWindow(sampleRate: Double) {
        let target = detector.configuration.liveWindowSize(sampleRate: sampleRate)
        if detector.configuration.analysisWindowSize != target {
            detector.configuration.analysisWindowSize = target
        }
    }
}
