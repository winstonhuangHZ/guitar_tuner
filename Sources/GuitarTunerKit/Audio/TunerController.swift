import Foundation
import Observation

#if canImport(AVFoundation)
import AVFoundation
#endif
#if os(iOS)
import AVFAudio
#endif

public enum TunerError: LocalizedError, Sendable {
    case noInputAvailable
    case engineFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noInputAvailable:
            "No audio input is available. Connect a microphone or check the system input settings."
        case let .engineFailed(message):
            "The audio engine could not start: \(message)"
        }
    }
}

/// The app-facing entry point: owns the audio graph, the DSP pipeline and the
/// observable state that the SwiftUI layer renders.
///
/// Threading model: audio tap (real-time) → ring buffer → analysis queue → main actor.
@MainActor
@Observable
public final class TunerController {
    public enum Status: Sendable, Equatable {
        case idle
        case requestingPermission
        case running
        case permissionDenied
        case failed(String)

        public var isRunning: Bool { self == .running }

        public var message: String? {
            switch self {
            case .idle: nil
            case .requestingPermission: "Waiting for microphone access…"
            case .running: nil
            case .permissionDenied: "Microphone access is off. Enable it in System Settings, then press Start."
            case let .failed(message): message
            }
        }
    }

    /// One point on the tuning history strip.
    public struct HistorySample: Sendable, Equatable, Identifiable {
        public let id: Int
        public let cents: Double
    }

    // MARK: - Observable state

    /// Higher values reject more background noise, but may miss quiet notes.
    // Start this calibration at the historical gate. Keep subsequent slider choices.
    private static let noiseRejectionKey = "noiseRejection.septemberBaseline"
    public var noiseRejection: Double = UserDefaults.standard.object(forKey: noiseRejectionKey) as? Double ?? NoiseFloorEstimator().multiplier {
        didSet {
            let value = min(max(noiseRejection, 2), 8)
            UserDefaults.standard.set(value, forKey: Self.noiseRejectionKey)
            pipeline.setNoiseGateMultiplier(value)
        }
    }

    public private(set) var bendTrainer: BendTrainer = {
        let defaults = UserDefaults.standard
        let saved = defaults.data(forKey: "bendSession")
            .flatMap { try? JSONDecoder().decode(BendSession.self, from: $0) }
        let target = defaults.object(forKey: "bendTargetCents") as? Double ?? saved?.targetCents ?? 200
        return BendTrainer(targetCents: target, lastResult: saved)
    }()

    @ObservationIgnored private lazy var bendCapture = bendTrainer

    public func resetBendTrainer(target: Double? = nil) {
        bendCapture.reset(target: target)
        bendTrainer = bendCapture
        if let target { UserDefaults.standard.set(target, forKey: "bendTargetCents") }
    }

    private func consumeBendReading(_ reading: TunerReading) {
        guard isRunning, captureOwners.values.contains(.bend) else { return }
        let playbackActive = playback.canContaminateInput(at: reading.timestamp)
        let completed = bendCapture.ingest(reading, playback: playbackActive)
        // Idle and acquisition timestamps are internal to the detector. Only changes
        // visible to the player need to invalidate the practice view.
        if bendCapture.state != bendTrainer.state || bendCapture.state == .measuring {
            bendTrainer = bendCapture
        }
        if let completed, let data = try? JSONEncoder().encode(completed) {
            UserDefaults.standard.set(data, forKey: "bendSession")
        }
    }

    public private(set) var status: Status = .idle
    public private(set) var reading: TunerReading = .idle
    public private(set) var detectedStringID: Int?
    public private(set) var permission: MicrophonePermissionStatus = .undetermined
    /// True once the analysis loop has delivered frames since the last start.
    public private(set) var hasAudioFrames = false
    /// Set when the engine runs but nothing ever arrives, with a hint about why.
    public private(set) var audioDiagnostic: String?
    public private(set) var isVoiceIsolationActive = false
    public private(set) var sampleRate: Double = 0
    public private(set) var history: [HistorySample] = []
    /// FFT display data for the spectrum view (updated at 10 Hz).
    public private(set) var spectrum: SpectrumSnapshot = .empty
    /// Twelve-bin pitch-class profile, and what it looks like as a chord (10 Hz).
    public private(set) var chromaFrame = 0
    public private(set) var chroma: ChromaProfile = .silent
    public private(set) var chordDetection: ChordDetection = .none
    /// Last target the tuner locked onto; kept so the display does not blank out the
    /// instant the string decays below the gate.
    public private(set) var lastStableTarget: PitchTarget?
    /// Filter + detector settings currently applied to the audio graph.
    public private(set) var activeProfile: AnalysisProfile

    /// The shape the practice mode is listening for.
    public var practiceTarget: ChordVoicing? {
        didSet {
            updateChordEvaluation()
            tunerSettings.practiceVoicingID = practiceTarget?.id
            scheduleSettingsSave()
        }
    }
    /// How the current audio compares with `practiceTarget`.
    public private(set) var chordEvaluation: ChordEvaluation?

    // MARK: Metronome, progression and history

    // Read-only from outside the module, but the practice/settings extensions write them.
    public internal(set) var isMetronomeRunning = false
    public internal(set) var metronomePattern: MetronomePattern = .commonTime
    public internal(set) var metronomeTempo: Double = 90
    public internal(set) var metronomeAccentsEnabled = true
    public internal(set) var metronomeVolume: Double = 0.7
    /// Most recently scheduled click, for the visual metronome.
    public internal(set) var lastBeat: MetronomeBeat?
    public internal(set) var progression: Progression = ProgressionTemplate.popFour.resolve(in: .cMajor)
    /// Key the progression is played in; its shapes are generated from this.
    public internal(set) var customProgression: CustomProgression?
    public internal(set) var customProgressionError: String?
    var progressionCountInBeats = 0
    var progressionAwaitingFirstBeat = false
    public internal(set) var progressionKey: ProgressionKey = .cMajor
    public internal(set) var progressionUpdate: ProgressionTrainer.BeatUpdate?
    public internal(set) var isProgressionRunning = false
    public internal(set) var tuningHistorySummary: TuningHistorySummary = .empty
    public internal(set) var isRecordingHistory = true

    // MARK: Input devices

    public internal(set) var availableInputDevices: [AudioInputDevice] = []
    public internal(set) var selectedInputDeviceID: String?

    // MARK: - User settings

    private var storedInputMode: AudioInputMode = .microphone
    private var storedSelection: TuningSelection = .default
    private var previousTuning: TuningPreset?
    private var completedStringIDs: Set<Int> = []
    public private(set) var suggestedString: InstrumentString?

    public var inputMode: AudioInputMode {
        get { storedInputMode }
        set { setInputMode(newValue) }
    }

    public var selection: TuningSelection {
        get { storedSelection }
        set { apply(selection: newValue) }
    }

    public var preset: TuningPreset {
        get { storedSelection.preset }
        set {
            var updated = storedSelection
            updated.preset = newValue
            updated.stringSelection = .automatic
            apply(selection: updated)
        }
    }

    public var customPresets: [TuningPreset] { tunerSettings.customPresets ?? [] }

    public func saveCustomPreset(id: String? = nil, name: String, midiNumbers: [Int]) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, (1...8).contains(midiNumbers.count),
              midiNumbers.allSatisfy({ (23...88).contains($0) }) else { return }
        let preset = TuningPreset(id: id ?? "custom-\(UUID().uuidString)", name: trimmed,
            instrument: "Custom", strings: midiNumbers.enumerated().map {
                InstrumentString(midiNumber: $0.element, label: "String \(midiNumbers.count - $0.offset)")
            })
        var presets = customPresets
        if let index = presets.firstIndex(where: { $0.id == preset.id }) { presets[index] = preset }
        else { presets.append(preset) }
        tunerSettings.customPresets = presets
        // Force refresh even when editing the currently selected preset.
        self.preset = preset
        scheduleSettingsSave()
    }

    public func deleteCustomPreset(id: String) {
        tunerSettings.customPresets = customPresets.filter { $0.id != id }
        if preset.id == id { preset = .standardGuitar }
        scheduleSettingsSave()
    }

    public var referencePitch: Double {
        get { storedSelection.referencePitch }
        set {
            var updated = storedSelection
            updated.referencePitch = min(max(newValue, 415), 466)
            apply(selection: updated)
        }
    }

    public var stringSelection: StringSelection {
        get { storedSelection.stringSelection }
        set {
            var updated = storedSelection
            updated.stringSelection = newValue
            apply(selection: updated)
        }
    }

    public var inTuneToleranceCents: Double {
        get { storedSelection.inTuneToleranceCents }
        set {
            var updated = storedSelection
            updated.inTuneToleranceCents = min(max(newValue, 1), 25)
            apply(selection: updated)
        }
    }

    /// Capo position in frets; every target string moves up with it.
    public var capoFret: Int {
        get { storedSelection.capoFret }
        set {
            var updated = storedSelection
            updated.capoFret = min(max(newValue, 0), TuningPreset.maximumCapoFret)
            updated.stringSelection = .automatic
            apply(selection: updated)
        }
    }

    // MARK: - Internals

    /// Keeps the engine-configuration observer alive without touching main-actor state
    /// from `deinit`.
    private final class NotificationToken: @unchecked Sendable {
        var value: NSObjectProtocol?

        deinit {
            if let value {
                NotificationCenter.default.removeObserver(value)
            }
        }
    }

    #if canImport(AVFoundation)
    // Internal rather than private so the practice/settings extensions in their own files
    // can reach them. They are not public API.
    @ObservationIgnored private(set) var engine = AVAudioEngine()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 2)
    /// The analysis path is muted here, *after* the tap, so the microphone is never sent
    /// to the speakers while the metronome or a reference tone is playing.
    private let analysisMixer = AVAudioMixerNode()
    let playback = PlaybackEngine()
    let settingsStore: SettingsStore
    var tunerSettings = TunerSettings.default
    var historyStore: TuningHistoryStore
    let asyncHistory: AsyncTuningHistory
    var historySummaryGeneration = 0
    var lastHistorySample: TuningSample?
    var settingsSaveTask: Task<Void, Never>?
    var trainer: ProgressionTrainer = ProgressionTrainer(
        progression: ProgressionTemplate.popFour.resolve(in: .cMajor)
    )
    /// Invalidates delayed beat callbacks when a run is stopped or restarted.
    var progressionRunToken = 0
    var historyRecordCount = 0
    #endif
    private let ringBuffer = AudioSampleRingBuffer()
    private let pipeline: AnalysisPipeline
    private let observerToken = NotificationToken()
    private var isEQAttached = false
    private var isTapInstalled = false
    private var isRawProbeInstalled = false
    private var nextHistoryID = 0
    private var wasInTune = false
    private var watchdogTask: Task<Void, Never>?
    @ObservationIgnored private var microphoneModeTask: Task<Void, Never>?

    public init(settingsStore: SettingsStore = SettingsStore(), historyStore: TuningHistoryStore = TuningHistoryStore()) {
        self.settingsStore = settingsStore
        self.historyStore = historyStore
        self.asyncHistory = AsyncTuningHistory(store: historyStore)
        let settings = settingsStore.load()
        self.tunerSettings = settings
        self.previousTuning = settings.previousPreset

        var selection = TuningSelection.default
        selection.preset = settings.preset
        selection.referencePitch = settings.referencePitch
        selection.stringSelection = settings.stringSelection
        selection.capoFret = settings.capoFret
        selection.inTuneToleranceCents = settings.inTuneToleranceCents
        self.storedSelection = selection
        self.storedInputMode = settings.inputMode
        self.selectedInputDeviceID = settings.inputDeviceID
        self.activeProfile = AnalysisProfile.make(inputMode: .microphone, selection: selection)
        self.pipeline = AnalysisPipeline(ringBuffer: ringBuffer, selection: selection)
        self.pipeline.setNoiseGateMultiplier(noiseRejection)
        self.metronomePattern = MetronomePattern.pattern(id: settings.metronomePatternID) ?? .commonTime
        self.metronomeTempo = settings.metronomeTempo
        self.metronomeAccentsEnabled = settings.metronomeAccentsEnabled
        self.metronomeVolume = settings.metronomeVolume
        self.isRecordingHistory = settings.recordsTuningHistory
        self.practiceTarget = settings.practiceVoicingID.flatMap { ChordLibrary.voicing(id: $0) }
        let template = settings.progressionID.flatMap { ProgressionTemplate.template(id: $0) } ?? .popFour
        let key = settings.progressionKeyID.isEmpty ? .cMajor : (ProgressionKey.key(id: settings.progressionKeyID) ?? .cMajor)
        self.progressionKey = key
        self.progression = template.resolve(in: key)
        self.trainer = ProgressionTrainer(progression: progression)

        pipeline.onReading = { [weak self] reading in
            Task { @MainActor in
                self?.apply(reading: reading)
            }
        }
        pipeline.onSpectrum = { [weak self] snapshot in
            Task { @MainActor in
                self?.spectrum = snapshot
            }
        }
        pipeline.onChroma = { [weak self] chroma in
            Task { @MainActor in
                self?.apply(chroma: chroma)
            }
        }

        #if canImport(AVFoundation)
        configureBands()
        observeAudioEngine()
        #endif

        updateSpectrumRange()
        refreshInputDevices()
        refreshHistorySummary()

        playback.onBeat = { [weak self] beat in
            guard let self else { return }
            self.lastBeat = beat
            guard self.isProgressionRunning else { return }
            let now = HostClock.now
            let delay = HostClock.seconds(from: now, to: beat.hostTime)
            let token = self.progressionRunToken
            if delay <= 0.002 {
                self.advanceProgressionIfNeeded()
                return
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard let self, !Task.isCancelled,
                      self.isProgressionRunning,
                      self.progressionRunToken == token else { return }
                self.advanceProgressionIfNeeded()
            }
        }
    }

    public var isRunning: Bool { status.isRunning }

    /// The target to show: the live reading, or the last one locked onto while the
    /// string is still ringing out.
    public var displayTarget: PitchTarget? {
        reading.target ?? lastStableTarget
    }

    // MARK: - Lifecycle

    private var learningPlaybackID: UUID?
    private var learningPlaybackOwner: UUID?
    private var captureGeneration = UUID()
    public enum CaptureWorkload: Sendable {
        case pitch, spectrum, chord, bend
    }

    private var captureOwners: [UUID: CaptureWorkload] = [:]

    public func requestCapture(for owner: UUID, workload: CaptureWorkload = .pitch) async {
        guard !Task.isCancelled else { return }
        captureOwners[owner] = workload
        updateCaptureWorkload()
        await start()
    }

    public func releaseCapture(for owner: UUID) {
        guard captureOwners.removeValue(forKey: owner) != nil else { return }
        if captureOwners.isEmpty { stop() }
        else { updateCaptureWorkload() }
    }

    private func updateCaptureWorkload() {
        pipeline.setWorkload(spectrum: captureOwners.values.contains(.spectrum),
                             chroma: captureOwners.values.contains(.chord))
    }

    public func stopLearningAudio(owner: UUID? = nil) {
        guard learningPlaybackID != nil, owner == nil || owner == learningPlaybackOwner else { return }
        learningPlaybackID = nil
        learningPlaybackOwner = nil
        playback.stopTone()
        #if canImport(AVFoundation)
        if !isRunning && !isMetronomeRunning {
            engine.stop()
            #if os(iOS)
            deactivateAudioSession()
            #endif
        }
        #endif
    }

    public func playLearningAudio(_ question: LearningQuestion, volume: Double, owner: UUID? = nil) async throws {
        #if canImport(AVFoundation)
        guard !isMetronomeRunning else { throw TunerError.engineFailed("Stop the metronome before playing a training reference.") }
        guard learningPlaybackID == nil || learningPlaybackOwner == owner else {
            throw TunerError.engineFailed("Another activity is playing a training reference.")
        }
        let id = UUID()
        learningPlaybackOwner = owner
        learningPlaybackID = id
        playback.stopTone()
        let rate = outputSampleRate
        let reference = referencePitch
        let samples = await Self.renderLearningAudio(question, rate: rate, reference: reference, volume: volume)
        guard !Task.isCancelled, learningPlaybackID == id, !samples.isEmpty else { return }
        do {
            try startPlaybackEngine()
            playback.playTone(samples)
        } catch {
            stopLearningAudio()
            throw error
        }
        #else
        throw TunerError.noInputAvailable
        #endif
    }

    func startPlaybackEngine() throws {
        #if canImport(AVFoundation)
        guard !engine.isRunning else { return }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        #endif
        playback.attach(to: engine, sampleRate: outputSampleRate)
        try engine.start()
        #else
        throw TunerError.noInputAvailable
        #endif
    }

    private nonisolated static func renderLearningAudio(
        _ question: LearningQuestion, rate: Double, reference: Double, volume: Double
    ) async -> [Float] {
        let partials: [Double]
        switch question.timbre {
        case 1: partials = [1, 0.18, 0.40, 0.11]
        case 2: partials = [1, 0.72, 0.12, 0.22, 0.06]
        default: partials = ToneSynthesizer.pluckPartials
        }
        return question.audio.enumerated().flatMap { index, notes -> [Float] in
            let frequencies = notes.map { NoteMath.frequency(midiNumber: $0, referencePitch: reference) }
            let beats = question.eventBeats.flatMap { $0.indices.contains(index) ? $0[index] : nil } ?? 1
            let duration = question.beatSeconds * Double(beats)
            if notes.isEmpty { return Array(repeating: 0, count: Int(rate * duration)) }
            let samples = ToneSynthesizer.chord(frequencies: frequencies, duration: duration, sampleRate: rate, partials: partials)
            let peak = samples.reduce(Float.zero) { max($0, abs($1)) }
            guard peak > 0 else { return samples }
            let gain = Float(min(1, max(0, volume))) * 0.8 / peak
            return samples.map { $0 * gain }
        }
    }

    public func toggle() async {
        if isRunning {
            stop()
        } else {
            await start()
        }
    }

    public func start() async {
        // Nothing to do while a start (including its permission request) is already in
        // flight — the request now has a deadline, so this cannot hang for long.
        guard !isRunning, status != .requestingPermission else { return }
        if captureOwners.isEmpty { pipeline.setWorkload(spectrum: true, chroma: true) }
        let generation = UUID()
        captureGeneration = generation
        status = .requestingPermission
        hasAudioFrames = false
        audioDiagnostic = nil

        let permission = await MicrophonePermission.request()
        self.permission = permission
        TunerLog.trace("microphone permission: \(permission)")

        guard captureGeneration == generation else { return }
        if permission == .denied {
            status = .permissionDenied
            return
        }

        // Access can remain undecided while the system prompt is on screen.
        // Opening the hardware in that state can block inside AVAudioEngine.inputNode.
        guard permission == .granted else {
            status = .idle
            audioDiagnostic = "Microphone access is pending. Allow access, then try again."
            return
        }

        do {
            try startEngine()
            pipeline.start()
            status = .running
            startAudioWatchdog()
            watchMicrophoneMode()
            TunerLog.trace("engine running at \(sampleRate) Hz, \(activeProfile.minFrequency)–\(activeProfile.maxFrequency) Hz search range")
        } catch {
            stopEngine()
            status = .failed(error.localizedDescription)
            TunerLog.trace("engine failed: \(error.localizedDescription)")
        }
    }

    public func stop() {
        captureGeneration = UUID()
        watchdogTask?.cancel()
        watchdogTask = nil
        microphoneModeTask?.cancel()
        microphoneModeTask = nil
        isVoiceIsolationActive = false
        pipeline.stop()
        stopEngine()
        status = .idle
        if isMetronomeRunning && !isProgressionRunning {
            do {
                try startPlaybackEngine()
                playback.startMetronome(pattern: metronomePattern, tempo: metronomeTempo,
                                         accents: metronomeAccentsEnabled, volume: metronomeVolume)
            } catch {
                stopMetronome()
            }
        }
        apply(reading: .idle)
        history.removeAll(keepingCapacity: true)
        spectrum = .empty
        chroma = .silent
        chordDetection = .none
        chordEvaluation = nil
        hasAudioFrames = false
        audioDiagnostic = nil
        lastStableTarget = nil
        wasInTune = false
    }

    /// A running engine that never produces a frame is the one failure the audio stack
    /// does not report by itself, so it gets its own deadline and message.
    private func startAudioWatchdog() {
        watchdogTask?.cancel()
        watchdogTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let self, !Task.isCancelled, self.isRunning, !self.hasAudioFrames else { return }
            self.audioDiagnostic = """
                The engine is running but no audio is arriving. If you launched the bare \
                executable, macOS attributes the microphone to your terminal — build the \
                app bundle with Scripts/make-macos-app.sh and open it from there.
                """
        }
    }

    public func openMicrophoneModes() {
        #if os(macOS) || os(iOS)
        AVCaptureDevice.showSystemUserInterface(.microphoneModes)
        #endif
    }

    private func watchMicrophoneMode() {
        #if os(macOS) || os(iOS)
        microphoneModeTask?.cancel()
        updateMicrophoneMode()
        microphoneModeTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, self.isRunning else { return }
                self.updateMicrophoneMode()
            }
        }
        #endif
    }

    private func updateMicrophoneMode() {
        #if os(macOS) || os(iOS)
        let mode = AVCaptureDevice.activeMicrophoneMode
        let isolation = mode == .voiceIsolation
        if isVoiceIsolationActive != isolation { isVoiceIsolationActive = isolation }
        #endif
    }

    // MARK: - Settings plumbing

    private func setInputMode(_ mode: AudioInputMode) {
        guard mode != storedInputMode else { return }
        storedInputMode = mode
        tunerSettings.inputMode = mode
        scheduleSettingsSave()
        applyProfile()
    }

    private func apply(selection: TuningSelection) {
        guard selection != storedSelection else { return }
        let presetChanged = selection.preset != storedSelection.preset
        if presetChanged {
            QuickSelections.shared.remember(tuning: selection.preset)
            previousTuning = storedSelection.preset
            tunerSettings.previousPreset = previousTuning
            completedStringIDs.removeAll()
            suggestedString = nil
        }
        storedSelection = selection
        if presetChanged {
            if let customProgression {
                stopProgression()
                do {
                    setProgression(try customProgression.resolve(tuning: selection.preset))
                } catch {
                    customProgressionError = error.localizedDescription
                }
            }
            lastStableTarget = nil
            history.removeAll(keepingCapacity: true)
        }
        tunerSettings.presetID = selection.preset.id
        tunerSettings.referencePitch = selection.referencePitch
        tunerSettings.capoFret = selection.capoFret
        tunerSettings.inTuneToleranceCents = selection.inTuneToleranceCents
        tunerSettings.lockedStringID = selection.stringSelection.lockedStringID
        scheduleSettingsSave()
        applyProfile()
    }

    private func applyProfile() {
        let profile = AnalysisProfile.make(inputMode: storedInputMode, selection: storedSelection)
        activeProfile = profile
        #if canImport(AVFoundation)
        configureBands()
        #endif
        pipeline.update(selection: storedSelection, profile: profile)
        updateSpectrumRange()
    }

    /// The spectrum axis follows the tuning: low enough for the lowest string, high
    /// enough to show its first few harmonics.
    private func updateSpectrumRange() {
        let presetRange = storedSelection.preset.frequencyRange(referencePitch: storedSelection.referencePitch)
        let lowest = presetRange?.lowerBound ?? 55
        let highest = presetRange?.upperBound ?? 1400
        let minFrequency = max(AnalysisProfile.absoluteMinFrequency, lowest * 0.55)
        let maxFrequency = min(8000, max(4000, highest * 5))
        pipeline.updateSpectrumFrequencyRange(min: minFrequency, max: maxFrequency)
    }

    // MARK: - Readings

    private func apply(reading newReading: TunerReading) {
        reading = newReading
        consumeBendReading(newReading)
        let stringID: Int?
        if case let .string(string) = newReading.target?.kind {
            stringID = string.id
        } else {
            stringID = nil
        }
        if detectedStringID != stringID { detectedStringID = stringID }
        updateStringSuggestion(newReading)
        if isRunning {
            if !hasAudioFrames { hasAudioFrames = true }
            if audioDiagnostic != nil { audioDiagnostic = nil }
        }
        if let target = newReading.target {
            if lastStableTarget != target { lastStableTarget = target }
        }
        appendHistoryPoint(cents: newReading.cents, isHeld: newReading.isHeld)
        updateHaptics(isInTune: newReading.isInTune)
        recordTuningSample(from: newReading)
    }

    private func updateStringSuggestion(_ reading: TunerReading) {
        var suggestion: InstrumentString?
        defer { if suggestedString != suggestion { suggestedString = suggestion } }
        guard capoFret == 0, case .automatic = stringSelection, let previousTuning,
              previousTuning.strings.count == preset.strings.count,
              !reading.isHeld, let frequency = reading.frequency, frequency.isFinite,
              frequency > 0 else { return }
        if reading.isInTune, case let .string(string) = reading.target?.kind,
           preset.strings.filter({ $0.midiNumber == string.midiNumber }).count == 1 {
            completedStringIDs.insert(string.id)
        }
        guard let target = TuningSuggestion.guess(frequency: frequency, previous: previousTuning,
            current: preset, completed: completedStringIDs, referencePitch: referencePitch),
            reading.target?.id != "string-\(target.id)" else { return }
        suggestion = target
    }

    /// A chroma frame arrived: identify the chord and score it against the practice target.
    private func apply(chroma newChroma: ChromaProfile) {
        guard isRunning else { return }
        chroma = newChroma
        chromaFrame &+= 1
        chordDetection = newChroma.isSilent ? .none : Self.chordDetector.detect(newChroma)
        if isProgressionRunning {
            trainer.ingest(chroma: newChroma, at: Date.timeIntervalSinceReferenceDate)
        }
        updateChordEvaluation()
    }

    private func updateChordEvaluation() {
        guard let target = practiceTarget, !chroma.isSilent else {
            chordEvaluation = nil
            return
        }
        chordEvaluation = Self.chordEvaluator.evaluate(
            chroma: chroma,
            target: target,
            detection: chordDetection
        )
    }

    private static let chordDetector = ChordDetector()
    private static let chordEvaluator = ChordEvaluator()

    private func appendHistoryPoint(cents: Double?, isHeld: Bool) {
        guard let cents, !isHeld else { return }
        nextHistoryID += 1
        history.append(HistorySample(id: nextHistoryID, cents: cents))
        if history.count > 96 {
            history.removeFirst(history.count - 96)
        }
    }

    private func updateHaptics(isInTune: Bool) {
        defer { wasInTune = isInTune }
        guard isInTune, !wasInTune else { return }
        if captureOwners.values.contains(.spectrum), UserDefaults.standard.bool(forKey: "toolkitTunerSounds"),
           !isMetronomeRunning, learningPlaybackID == nil {
            playback.playTone(ToneSynthesizer.click(accented: true, sampleRate: outputSampleRate, amplitude: 0.14))
        }
        #if os(iOS)
        if UserDefaults.standard.object(forKey: "toolkitTunerHaptics") as? Bool ?? true {
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
        }
        #endif
    }

    // MARK: - Audio graph

    #if canImport(AVFoundation)
    /// Creates the audio tap closure *outside* the main actor.
    ///
    /// This is not cosmetic. A closure literal written inside a `@MainActor` method
    /// inherits that isolation whenever the API's parameter type is not `@Sendable` —
    /// which is the case for `AVAudioNodeTapBlock` in the current SDK. AVFAudio calls the
    /// tap on its own realtime messenger thread, so the Swift runtime's actor-isolation
    /// check traps (`dispatch_assert_queue_fail` → SIGILL) the first time a buffer
    /// arrives, and the app dies the moment the microphone starts delivering audio.
    /// Building the closure in a `nonisolated` function keeps it unisolated.
    private nonisolated static func makeTapHandler(
        _ ringBuffer: AudioSampleRingBuffer, probe: InputLevelProbe?
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            probe?.measure(buffer)
            ringBuffer.append(buffer)
        }
    }

    private nonisolated static func makeInputProbeHandler(_ probe: InputLevelProbe) -> AVAudioNodeTapBlock {
        { buffer, _ in probe.measure(buffer) }
    }

    /// Same reasoning as `makeTapHandler`: build the observer closure outside the main
    /// actor and hop back with an explicit `Task { @MainActor in … }`.
    private nonisolated static func makeConfigurationChangeHandler(
        _ controller: TunerController
    ) -> @Sendable (Notification) -> Void {
        { notification in
            guard let engine = notification.object as? AVAudioEngine else { return }
            let source = ObjectIdentifier(engine)
            Task { @MainActor in
                guard ObjectIdentifier(controller.engine) == source else { return }
                controller.handleConfigurationChange()
            }
        }
    }

    private func observeAudioEngine() {
        if let token = observerToken.value { NotificationCenter.default.removeObserver(token) }
        observerToken.value = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main,
            using: Self.makeConfigurationChangeHandler(self)
        )
    }

    func rebuildAudioEngine() {
        tearDownGraph()
        playback.detach(from: engine)
        if analysisMixer.engine != nil { engine.detach(analysisMixer) }
        if isEQAttached { engine.detach(eqNode) }
        isEQAttached = false
        engine = AVAudioEngine()
        observeAudioEngine()
    }

    private func startEngine() throws {
        #if os(iOS)
        try activateAudioSession()
        #endif

        do {
            try buildAndStartEngine(inputDeviceID: selectedInputDeviceID)
        } catch {
            TunerLog.trace("engine failed to start: \(error.localizedDescription)")
            #if os(macOS)
            let failedDevice = selectedInputDeviceID
            rebuildAudioEngine()
            // A new engine can pick up the system route even when the previous HAL unit
            // retained a stale device or format. Preserve the user's explicit selection.
            if failedDevice != nil { TunerLog.trace("retrying with the system default input device") }
            try buildAndStartEngine(inputDeviceID: nil)
            #else
            throw error
            #endif
        }
    }

    /// Builds the graph and starts it. Everything above is policy; this is the mechanics.
    private func buildAndStartEngine(inputDeviceID: String?) throws {
        tearDownGraph()

        // Apply the chosen capture device *before* any format is read or any connection is
        // made. Changing the HAL device invalidates formats that are already bound to the
        // graph, which silently kills the input — or makes `engine.start()` fail.
        try applyInputDevice(id: inputDeviceID)

        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw TunerError.noInputAvailable
        }

        ringBuffer.reset(sampleRate: format.sampleRate)
        sampleRate = format.sampleRate

        if !isEQAttached {
            engine.attach(eqNode)
            isEQAttached = true
        }
        configureBands()

        engine.connect(input, to: eqNode, format: format)
        if analysisMixer.engine == nil {
            engine.attach(analysisMixer)
        }
        engine.connect(eqNode, to: analysisMixer, format: format)
        engine.connect(analysisMixer, to: engine.mainMixerNode, format: format)
        // Analysis only: mute the microphone *after* the tap, so the metronome and
        // reference tones can play at full volume without ever monitoring the input.
        analysisMixer.outputVolume = 0
        engine.mainMixerNode.outputVolume = 1

        // `prepare()` before attaching the player: until the graph is prepared the mixer
        // can report a 0 Hz output format, and the player was silently skipped.
        engine.prepare()
        playback.attach(to: engine, sampleRate: outputSampleRate)

        let rawProbe = TunerLog.isEnabled ? InputLevelProbe(channelCount: Int(format.channelCount)) : nil
        let filteredProbe = TunerLog.isEnabled ? InputLevelProbe(channelCount: Int(format.channelCount)) : nil
        if let rawProbe {
            input.installTap(onBus: 0, bufferSize: 2048, format: nil, block: Self.makeInputProbeHandler(rawProbe))
            isRawProbeInstalled = true
        }
        pipeline.setLevelProbes(raw: rawProbe, filtered: filteredProbe)
        #if os(macOS)
        if TunerLog.isEnabled {
            let route = AudioInputDevices.captureRoute(on: input.audioUnit)
            TunerLog.trace("capture route=\(route) requested=\(inputDeviceID ?? "default") micMode=\(AVCaptureDevice.activeMicrophoneMode.rawValue)")
        }
        #endif

        eqNode.installTap(
            onBus: 0,
            bufferSize: 2048,
            format: format,
            block: Self.makeTapHandler(ringBuffer, probe: filteredProbe)
        )
        isTapInstalled = true

        do {
            try engine.start()
        } catch {
            throw TunerError.engineFailed(error.localizedDescription)
        }
        TunerLog.trace("engine started: input \(format.sampleRate) Hz \(format.channelCount) ch, output \(outputSampleRate) Hz")
    }

    private func stopEngine() {
        tearDownGraph()
        #if os(iOS)
        deactivateAudioSession()
        #endif
    }

    private func tearDownGraph() {
        if isRawProbeInstalled {
            engine.inputNode.removeTap(onBus: 0)
            isRawProbeInstalled = false
        }
        if isTapInstalled {
            eqNode.removeTap(onBus: 0)
            isTapInstalled = false
        }
        engine.stop()
        // Only tear down connections that exist: disconnecting a node that was never
        // attached (the very first start) is not allowed.
        if isEQAttached {
            engine.disconnectNodeOutput(engine.inputNode)
            engine.disconnectNodeOutput(eqNode)
        }
    }

    private func configureBands() {
        let profile = activeProfile
        let bands = eqNode.bands
        guard bands.count >= 2 else { return }
        apply(
            band: bands[0],
            filterType: .highPass,
            frequency: profile.highPassFrequency,
            bandwidth: profile.filterBandwidth
        )
        apply(
            band: bands[1],
            filterType: .lowPass,
            frequency: profile.lowPassFrequency,
            bandwidth: profile.filterBandwidth
        )
    }

    private func apply(
        band: AVAudioUnitEQFilterParameters,
        filterType: AVAudioUnitEQFilterType,
        frequency: Double?,
        bandwidth: Double
    ) {
        guard let frequency, frequency > 0 else {
            band.bypass = true
            return
        }
        band.filterType = filterType
        band.frequency = Float(frequency)
        band.bandwidth = Float(bandwidth)
        band.gain = 0
        band.bypass = false
    }

    /// Headphones plugged in, a Bluetooth device connected, the default device changed…
    /// the graph has to be rebuilt with the new hardware format.
    private func handleConfigurationChange() {
        guard isRunning, !engine.isRunning else { return }
        do {
            try startEngine()
            updateMicrophoneMode()
        } catch {
            isVoiceIsolationActive = false
            pipeline.stop()
            stopEngine()
            status = .failed(error.localizedDescription)
        }
    }
    #else
    private func startEngine() throws { throw TunerError.noInputAvailable }
    private func stopEngine() {}
    private func handleConfigurationChange() {}
    #endif

    #if os(iOS)
    private func activateAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        // The app records the instrument while also playing reference tones and a
        // metronome. `.record` silences virtually all output, so it cannot be used here.
        // `.measurement` disables AGC and most input DSP while remaining compatible with
        // simultaneous playback.
        try session.setCategory(.playAndRecord, mode: .measurement, options: [])
        try session.setPreferredSampleRate(48_000)
        try session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true, options: [])

        // On some iPhones `playAndRecord` initially routes playback to the receiver.
        // Only correct that route; headphones, Bluetooth and other external outputs stay
        // untouched so users can listen without monitoring the microphone over a speaker.
        let isUsingReceiver = session.currentRoute.outputs.contains {
            $0.portType == .builtInReceiver
        }
        if isUsingReceiver {
            try session.overrideOutputAudioPort(.speaker)
        }
    }

    private func deactivateAudioSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
    #endif
}
