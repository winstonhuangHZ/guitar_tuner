import GuitarTunerKit
import SwiftUI
import UniformTypeIdentifiers

struct LearningView: View {
    @Environment(\.scenePhase) private var scenePhase
    let controller: TunerController
    let modes: [LearningMode]
    @State private var selection: LearningMode
    @State private var difficulty: LearningDifficulty = .beginner
    @State private var count = 10
    @State private var chordScope = 0
    @State private var generationRequest: UUID?
    @State private var generating = false
    @State private var timed = false
    @State private var intervalStyle = 0
    @State private var cents = 0.0
    @State private var volume = 0.65
    @State private var questions: [LearningQuestion] = []
    @State private var index = 0
    @State private var answer: Int?
    @State private var correct = 0
    @State private var skipped = 0
    @State private var review: [LearningQuestion] = []
    @State private var result: LearningResult?
    @State private var run = UUID()
    @State private var seconds = 0.0
    @State private var activeSince: ContinuousClock.Instant?
    @State private var memoryVisible = false
    @State private var memoryHint = false
    @State private var assisted = 0
    @State private var mixedChordQuiz = false
    @State private var strategy = PracticeReview.Strategy.balanced
    @State private var retriedSkills: Set<String> = []
    @State private var buildNotes: Set<Int> = []
    @State private var tapRhythm = false
    @State private var tapTimes: [Double] = []
    @State private var canTapRhythm = false
    @State private var waitingForSilence = false
    @State private var pitchTolerance = 25
    @State private var selectedChords: Set<ChordChoice> = []
    @State private var error: String?
    @State private var captureOwner = UUID()
    @State private var showShape = false
    @State private var feedback = "No signal"
    @State private var evidenceStart: ContinuousClock.Instant?
    @State private var questionStarted = 0.0
    @State private var confirmationTimes: [Double] = []
    @State private var uncertain = 0
    @State private var hadUncertainty = false
    @State private var noSignal = 0
    @State private var hadNoSignal = false
    @State private var pitchReady = false
    @State private var decay = 0.45
    @State private var playingChordReference = false
    @State private var playbackTask: Task<Void, Never>?
    @AppStorage("recordsPracticeJournal") private var recordsPractice = true

    init(controller: TunerController, modes: [LearningMode]) {
        self.controller = controller
        self.modes = modes
        _selection = State(initialValue: modes[0])
    }

    var body: some View {
        ToolkitPage(title: modes == LearningMode.games ? "Games" : "Ear Training") {
            ToolkitSection {
                if let result {
                    Text("Session complete").font(.system(.title, design: .rounded).weight(.semibold))
                    Text("\(result.correct) / \(result.total) correct · \(result.skipped) skipped")
                    if result.total > 0 {
                        Text(Double(result.correct) / Double(result.total), format: .percent.precision(.fractionLength(0)))
                    }
                    let errors = Dictionary(grouping: result.review, by: \.explanation)
                    ForEach(errors.keys.sorted(), id: \.self) { key in
                        Text("\(key) · \(errors[key]?.count ?? 0) to review")
                    }
                    if assisted > 0 { Text("\(assisted) correct with a hint") }
                    if uncertain > 0 { Text("\(uncertain) question(s) with uncertain input") }
                    if noSignal > 0 { Text("\(noSignal) question(s) with no signal") }
                    if !confirmationTimes.isEmpty {
                        Text("Mean confirmation time \(confirmationTimes.reduce(0, +) / Double(confirmationTimes.count), specifier: "%.2f") s")
                    }
                    Button("Practice again") { generate() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                    Button("Review missed questions") { begin(result.review) }.disabled(result.review.isEmpty)
                    Button("Setup") { reset() }
                } else if questions.indices.contains(index) {
                    session(questions[index])
                } else {
                    setup
                }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .buttonStyle(ToolkitButtonStyle())
        }
        .onDisappear { reset() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, activeSince != nil {
                pause()
            }
        }
        .onChange(of: controller.chromaFrame) { _, _ in
            if selection.usesChordInput { checkPerformance() }
        }
        .onChange(of: controller.reading.timestamp) { _, _ in
            if selection == .pitchMatch { checkPerformance() }
        }
        .onChange(of: controller.status) { _, status in
            guard selection == .pitchMatch, feedback == "Listen to the reference",
                  status == .requestingPermission || status.isRunning else { return }
            stopAudio()
            pitchReady = false
            feedback = "Waiting to play the reference"
            error = "Stop listening in other windows before pitch matching."
        }
        .onChange(of: controller.preset) { _, _ in reset() }
        .onChange(of: controller.capoFret) { _, _ in reset() }
        .task(id: generationRequest) {
            guard generationRequest != nil else { return }
            await generateQuestions()
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Activity").tunerSectionTitle()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(modes) { mode in
                    Button {
                        selection = mode
                    } label: {
                        HStack {
                            Text(mode.rawValue)
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(ToolkitButtonStyle(prominent: mode == selection))
                    .accessibilityAddTraits(mode == selection ? .isSelected : [])
                }
            }.disabled(generating)
            Divider()
            Text("Difficulty").tunerSectionTitle()
            Picker("Difficulty", selection: $difficulty) {
                ForEach(LearningDifficulty.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            if [.name, .shape, .memory, .build].contains(selection) {
                Picker("What to practise", selection: $chordScope) {
                    Text("Chords for this level").tag(0)
                    Text("C, G, D and Em").tag(1)
                    Text("Favorites").tag(2)
                }
            }
            if selection.usesChordInput {
                DisclosureGroup("Choose chords") {
                    ForEach(ChordLibrary.guitar) { shape in
                        let choice = ChordChoice(root: shape.root, quality: shape.quality)
                        Toggle(shape.name, isOn: Binding(
                            get: { selectedChords.contains(choice) },
                            set: { enabled in
                                if enabled { selectedChords.insert(choice) } else { selectedChords.remove(choice) }
                            }
                        ))
                    }
                }
                Text(selectedChords.isEmpty ? "Use suggested shapes" :
                     "\(selectedChords.count) selected").foregroundStyle(.secondary)
            }
            if selection == .name { Toggle("Mix naming and shape questions", isOn: $mixedChordQuiz) }
            if selection == .rhythm { Toggle("Listen and tap back", isOn: $tapRhythm) }
            if selection == .pitchMatch {
                Picker("Pitch tolerance", selection: $pitchTolerance) {
                    ForEach([10, 15, 25, 50], id: \.self) { Text("\($0)¢").tag($0) }
                }
                Text("Targets use the first six positions of \(controller.preset.name), relative to capo.")
                    .foregroundStyle(.secondary)
            }
            if !selection.usesMicrophone {
                Picker("Study strategy", selection: $strategy) {
                    ForEach(PracticeReview.Strategy.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            Text("Questions").tunerSectionTitle()
            Picker("Questions", selection: $count) {
                ForEach([5, 10, 20], id: \.self) { Text("\($0)").tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            if selection == .interval {
                Picker("Direction", selection: $intervalStyle) {
                    Text("Ascending").tag(0)
                    Text("Descending").tag(1)
                    Text("Harmonic").tag(2)
                    Text("Mixed").tag(3)
                }
            }
            if selection == .switching {
                Text("Experimental. Time is measured from the prompt to confirmation.")
                    .foregroundStyle(.secondary)
            }
            if selection == .pitchMatch {
                Slider(value: $decay, in: 0.25...1.5, step: 0.05) { Text("Playback decay") }
                Text("Playback decay \(decay, specifier: "%.2f") s")
            }
            if selection == .sharpFlat {
                Picker("Offset", selection: $cents) {
                    Text("Use difficulty").tag(0.0)
                    ForEach([5.0, 10, 20, 35, 50], id: \.self) { Text("\(Int($0))¢").tag($0) }
                }
            }
            Toggle("Show elapsed time", isOn: $timed)
            Button("Start") { generate() }.buttonStyle(ToolkitButtonStyle(prominent: true)).disabled(generating)
            if generating { ProgressView("Generating questions…") }
            let missed = PracticeJournal.shared.sessions.filter { session in
                guard session.mode == selection, session.difficulty == difficulty else { return false }
                if modes == LearningMode.earTraining { return true }
                return session.tuning == controller.preset && session.capo == controller.capoFret
            }.flatMap(\.review)
            if !missed.isEmpty {
                Button("Practice review questions") {
                    var pool = missed
                    var selected: [LearningQuestion] = []
                    while selected.count < count, let question = pool.randomElement() {
                        selected.append(question)
                        pool.removeAll { $0 == question }
                    }
                    begin(selected)
                }
            }
        }
    }

    private func session(_ item: LearningQuestion) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Question \(index + 1) of \(questions.count)").tunerSectionTitle().monospacedDigit()
                Spacer()
                if timed {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(Duration.seconds(elapsed), format: .time(pattern: .minuteSecond))
                            .monospacedDigit()
                    }
                }
                Button(activeSince == nil ? "Resume" : "Pause") {
                    if activeSince == nil { resume() } else { pause() }
                }
                Button("Exit") { reset() }
            }
            ProgressView(value: Double(index), total: Double(questions.count))
                .tint(TunerTheme.accent)
            if activeSince != nil {
                Text(selection == .memory && memoryVisible ? "Memorize this shape" : item.prompt).font(.system(.title2, design: .rounded).weight(.semibold))
                if let diagram = item.diagram, selection.usesChordInput ? showShape : selection != .memory || memoryVisible {
                    ChordDiagramView(voicing: diagram, revealsName: false)
                        .frame(height: 180).frame(maxWidth: .infinity).tunerInset()
                }
                if memoryVisible {
                    Button("Ready") { memoryVisible = false }
                        .buttonStyle(ToolkitButtonStyle(prominent: true))
                } else if selection == .memory, answer == nil {
                    Button(memoryHint ? "Look again · assisted" : "Show shape as a hint") {
                        memoryHint = true
                        memoryVisible = true
                    }
                }
                if selection == .switching, questions.indices.contains(index + 1) {
                    Text("Next · \(questions[index + 1].explanation)").foregroundStyle(.secondary)
                }
                if !item.audio.isEmpty {
                    HStack {
                        Button("Play / replay", systemImage: "speaker.wave.2") { play(item) }
                        Slider(value: $volume, in: 0...1) { Text("Volume") }.frame(maxWidth: 140)
                    }
                }
                if selection.usesMicrophone {
                    Text(controller.status.message ?? feedback)
                    if selection.usesChordInput {
                        Toggle("Show shape", isOn: $showShape)
                        if let diagram = item.diagram {
                            Button("Hear reference chord", systemImage: "speaker.wave.2") {
                                play(LearningQuestion.chordReference(diagram.notes.map {
                                    $0.midiNumber + controller.capoFret
                                }))
                            }
                            .disabled(playingChordReference)
                        }
                    }
                    if controller.status == .permissionDenied {
                        Button("Retry microphone access") { Task { await controller.requestCapture(for: captureOwner, workload: selection.usesChordInput ? .chord : .pitch) } }
                    }
                }
                if let offsets = item.tapOffsets {
                    Text("\(tapTimes.count) / \(offsets.count) taps")
                    Button("Tap") {
                        tapTimes.append(ProcessInfo.processInfo.systemUptime)
                        if tapTimes.count == offsets.count {
                            submit(RhythmTaps.matches(tapTimes, offsets: offsets,
                                                     beatSeconds: item.beatSeconds) ? 0 : -1, for: item)
                        }
                    }
                    .disabled(!canTapRhythm || answer != nil)
                    Button("Clear taps") { tapTimes = [] }.disabled(answer != nil || tapTimes.isEmpty)
                } else if let required = item.requiredPitchClasses {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))]) {
                        ForEach(0..<12) { note in
                            Button {
                                if buildNotes.contains(note) { buildNotes.remove(note) }
                                else { buildNotes.insert(note) }
                            } label: {
                                Text((buildNotes.contains(note) ? "✓ " : "") + noteName(note))
                                    .frame(minHeight: 44)
                            }
                            .accessibilityAddTraits(buildNotes.contains(note) ? .isSelected : [])
                            .disabled(answer != nil)
                        }
                    }
                    if answer == nil {
                        Button("Check notes") { submit(buildNotes == required ? 0 : -1, for: item) }
                            .disabled(buildNotes.isEmpty)
                    } else {
                        let missing = required.subtracting(buildNotes).sorted().map(noteName)
                        let extra = buildNotes.subtracting(required).sorted().map(noteName)
                        if !missing.isEmpty { Text("Missing · " + missing.joined(separator: ", ")) }
                        if !extra.isEmpty { Text("Extra · " + extra.joined(separator: ", ")) }
                    }
                } else if !memoryVisible {
                    if item.shapes.isEmpty {
                        ForEach(item.choices.indices, id: \.self) { option in
                            Button { submit(option, for: item) } label: {
                                HStack {
                                    Text(item.choices[option])
                                    Spacer()
                                    if answer != nil && option == item.correct { Image(systemName: "checkmark") }
                                    else if answer == option { Image(systemName: "xmark") }
                                }
                            }.disabled(answer != nil)
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))]) {
                            ForEach(item.shapes.indices, id: \.self) { option in
                                Button { submit(option, for: item) } label: {
                                    VStack {
                                        Text(item.choices[option])
                                        ChordDiagramView(voicing: item.shapes[option], revealsName: false).frame(height: 145)
                                    }
                                }
                                .disabled(answer != nil)
                            }
                        }
                    }
                }
                if let answer {
                    Text(answer == item.correct ? "Correct · \(item.explanation)" : "Answer · \(item.explanation)")
                        .fontWeight(.semibold)
                    if [.name, .shape, .memory].contains(selection),
                       let voicing = item.diagram ?? (item.shapes.indices.contains(item.correct) ? item.shapes[item.correct] : nil) {
                        DisclosureGroup("Show chord notes and fingering") {
                            Text(voicing.notes.map {
                                Note(midiNumber: $0.midiNumber + controller.capoFret).description()
                            }.joined(separator: ", "))
                            AlternateVoicingsView(voicing: voicing)
                        }
                    }
                    Button("Continue") { advance() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                } else {
                    Button("Skip") {
                        skipped += 1
                        recordAttempt(.skipped, item: item)
                        review.append(item)
                        advance()
                    }
                }
            } else {
                Text("Paused").font(.title2)
            }
        }
        .task(id: activeSince != nil && selection.usesChordInput) {
            if activeSince != nil && selection.usesChordInput {
                await controller.requestCapture(for: captureOwner, workload: selection.usesChordInput ? .chord : .pitch)
            }
        }
    }

    private func noteName(_ pitchClass: Int) -> String {
        Note(midiNumber: 60 + pitchClass).name.sharpName
    }

    private var elapsed: Double {
        guard let activeSince else { return seconds }
        let duration = activeSince.duration(to: .now).components
        return seconds + Double(duration.seconds) + Double(duration.attoseconds) / 1e18
    }

    private func generate() {
        generating = true
        error = nil
        generationRequest = UUID()
    }

    private func generateQuestions() async {
        let mode = selection
        let difficulty = difficulty
        let tuning = controller.preset
        let capo = controller.capoFret
        let count = count
        let cents = cents
        let intervalStyle = intervalStyle
        let tapRhythm = tapRhythm
        let mixedChordQuiz = mixedChordQuiz
        let range: [ChordChoice]?
        if mode.usesChordInput {
            range = selectedChords.isEmpty ? nil : selectedChords.sorted { $0.id < $1.id }
        } else {
            switch chordScope {
            case 1:
                range = [.init(root: .c, quality: .major), .init(root: .g, quality: .major),
                         .init(root: .d, quality: .major), .init(root: .e, quality: .minor)]
            case 2:
                range = QuickSelections.shared.favoriteChords.map {
                    ChordChoice(root: InstrumentCalculations.transpose($0.root, by: -capo), quality: $0.quality)
                }
            default:
                range = nil
            }
        }
        let task = Task.detached(priority: .userInitiated) {
            LearningQuestions.make(mode: mode, difficulty: difficulty, count: count, tuning: tuning,
                                   capo: capo, cents: cents > 0 ? cents : nil, intervalStyle: intervalStyle,
                                   chordRange: range, mixedChordQuiz: mixedChordQuiz, tapRhythm: tapRhythm, seed: UInt64.random(in: .min ... .max))
        }
        let items = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        guard !Task.isCancelled else { return }
        generating = false
        if items.isEmpty { error = "This chord range and tuning do not supply enough playable choices." }
        else {
            let order = PracticeJournal.shared.review.order(items.map(skillKey), strategy: mode.usesMicrophone ? .balanced : strategy, at: .now)
            begin(order.map { items[$0] })
        }
    }

    private func begin(_ items: [LearningQuestion]) {
        reset()
        questions = items
        memoryVisible = selection == .memory
        resume()
    }

    private func resume() {
        activeSince = .now
        run = UUID()
    }

    private func checkPerformance() {
        guard activeSince != nil, !playingChordReference, controller.isRunning, questions.indices.contains(index) else { return }
        let item = questions[index]
        let outcome: String
        if selection == .pitchMatch {
            guard pitchReady, let target = item.targetNote else { return }
            let reading = controller.reading
            if let frequency = reading.rawFrequency, reading.rms >= reading.gate, !reading.isHeld {
                let expected = NoteMath.frequency(midiNumber: target, referencePitch: controller.referencePitch)
                outcome = abs(1200 * log2(frequency / expected)) <= Double(pitchTolerance) ? "Correct" : "Different pitch"
            } else {
                outcome = reading.rms >= reading.gate && reading.rms > 0 ? "Uncertain" : "No signal"
            }
        } else {
            guard let diagram = item.diagram else { return }
            let shift = controller.capoFret
            let tuning = TuningPreset(id: diagram.tuning.id, name: diagram.tuning.name,
                                      instrument: diagram.tuning.instrument, strings: diagram.tuning.strings(capoFret: shift))
            let root = NoteName(rawValue: (diagram.root.rawValue + shift) % 12) ?? diagram.root
            let target = ChordVoicing(id: diagram.id, root: root, quality: diagram.quality,
                                      tuning: tuning, frets: diagram.frets, baseFret: diagram.baseFret)
            let chroma = controller.chroma
            let evaluation = ChordEvaluator().evaluate(chroma: chroma, target: target)
            if chroma.isSilent { outcome = "No signal" }
            else if evaluation.isCorrect && evaluation.notes.filter({ $0.verdict == .correct }).count >= target.pitchClasses.count - 1 {
                outcome = "Correct"
            } else if chroma.soundingPitchClasses(above: 0.6).count >= target.pitchClasses.count,
                      !evaluation.unexpectedNoteNames.isEmpty {
                outcome = "Different chord"
            } else { outcome = "Uncertain" }
        }
        if waitingForSilence {
            guard outcome == "No signal" else {
                feedback = "Mute the strings, then play again"
                return
            }
            waitingForSilence = false
        }
        feedback = outcome
        if outcome == "No signal" && !hadNoSignal {
            noSignal += 1
            hadNoSignal = true
        }
        if outcome == "Uncertain" && !hadUncertainty {
            uncertain += 1
            hadUncertainty = true
        }
        guard outcome == "Correct" else { evidenceStart = nil; return }
        guard let evidenceStart else { self.evidenceStart = .now; return }
        guard evidenceStart.duration(to: .now) >= .milliseconds(300) else { return }
        correct += 1
        recordAttempt(.correct, item: item)
        if selection == .switching { confirmationTimes.append(elapsed - questionStarted) }
        advance()
    }

    private func submit(_ option: Int, for item: LearningQuestion) {
        guard answer == nil, activeSince != nil, questions.indices.contains(index),
              questions[index] == item else { return }
        answer = option
        let outcome: PracticeReview.Outcome = option != item.correct ? .incorrect : memoryHint ? .assisted : .correct
        recordAttempt(outcome, item: item)
        let key = skillKey(item)
        if strategy == .smart, outcome == .incorrect,
           let insertion = PracticeReview.retryIndex(after: index, count: questions.count),
           !questions[(index + 1)...].contains(where: { skillKey($0) == key }),
           retriedSkills.insert(key).inserted {
            questions.insert(item, at: insertion)
        }
        if option == item.correct, !memoryHint {
            correct += 1
        } else {
            if option == item.correct { assisted += 1 }
            review.append(item)
        }
    }

    private func skillKey(_ item: LearningQuestion) -> String {
        let context = selection.usesMicrophone || LearningMode.games.contains(selection)
            ? controller.preset.strings.map { String($0.midiNumber) }.joined(separator: ",") + "/\(controller.capoFret)"
            : ""
        return [selection.rawValue, context, item.explanation].joined(separator: "|")
    }

    private func recordAttempt(_ outcome: PracticeReview.Outcome, item: LearningQuestion) {
        guard recordsPractice else { return }
        let shape = item.diagram ?? (item.shapes.indices.contains(item.correct) ? item.shapes[item.correct] : nil)
        let identity = shape?.frets.map { $0.map(String.init) ?? "x" }.joined(separator: "-")
            ?? String(describing: item.audio)
        PracticeJournal.shared.record(outcome, skill: skillKey(item), item: identity)
    }

    private func advance() {
        stopAudio()
        feedback = "No signal"
        questionStarted = elapsed
        waitingForSilence = selection.usesMicrophone
        buildNotes = []
        tapTimes = []
        canTapRhythm = false
        evidenceStart = nil
        hadUncertainty = false
        hadNoSignal = false
        pitchReady = false
        answer = nil
        index += 1
        memoryHint = false
        run = UUID()
        if index < questions.count {
            memoryVisible = selection == .memory
        } else {
            pause()
            let summary = LearningResult(mode: selection, difficulty: difficulty, seconds: seconds,
                                         correct: correct, total: questions.count, skipped: skipped, review: review,
                                         uncertain: uncertain, noSignal: noSignal, confirmationTimes: confirmationTimes,
                                         tuning: controller.preset, capo: controller.capoFret)
            result = summary
            if recordsPractice { PracticeJournal.shared.record(summary) }
        }
    }

    private func pause() {
        seconds = elapsed
        activeSince = nil
        evidenceStart = nil
        pitchReady = false
        controller.releaseCapture(for: captureOwner)
        run = UUID()
        stopAudio()
        captureOwner = UUID()
        tapTimes = []
        canTapRhythm = false
    }

    private func reset() {
        pause()
        generationRequest = nil
        generating = false
        questions = []
        retriedSkills = []
        result = nil
        answer = nil
        index = 0
        correct = 0
        assisted = 0
        memoryHint = false
        skipped = 0
        uncertain = 0
        noSignal = 0
        hadNoSignal = false
        hadUncertainty = false
        confirmationTimes = []
        questionStarted = 0
        waitingForSilence = selection.usesMicrophone
        buildNotes = []
        tapTimes = []
        canTapRhythm = false
        showShape = false
        seconds = 0
        review = []
        error = nil
    }

    private func stopAudio() {
        playbackTask?.cancel()
        playbackTask = nil
        playingChordReference = false
        controller.stopLearningAudio(owner: captureOwner)
    }

    private func play(_ item: LearningQuestion) {
        stopAudio()
        error = nil
        if selection == .pitchMatch {
            pitchReady = false
            evidenceStart = nil
            controller.releaseCapture(for: captureOwner)
            guard !controller.isRunning, controller.status != .requestingPermission else {
                error = "Stop listening in other windows before pitch matching."
                feedback = "Waiting to play the reference"
                return
            }
            feedback = "Listen to the reference"
        }
        let playbackRun = run
        if selection.usesChordInput {
            playingChordReference = true
            waitingForSilence = true
            evidenceStart = nil
            feedback = "Playing reference"
        }
        if item.tapOffsets != nil {
            canTapRhythm = false
            tapTimes = []
        }
        playbackTask = Task {
            do {
                try await controller.playLearningAudio(item, volume: volume, owner: captureOwner)
                if selection.usesChordInput {
                    try await Task.sleep(for: .seconds(item.beatSeconds))
                    guard !Task.isCancelled, run == playbackRun else { return }
                    controller.stopLearningAudio(owner: captureOwner)
                    playingChordReference = false
                    feedback = "Mute the strings, then play"
                }
                if item.tapOffsets != nil {
                    try await Task.sleep(for: .seconds(item.beatSeconds * Double(item.audio.count)))
                    guard !Task.isCancelled, run == playbackRun else { return }
                    controller.stopLearningAudio(owner: captureOwner)
                    canTapRhythm = true
                }
                if selection == .pitchMatch {
                    try await Task.sleep(for: .seconds(item.beatSeconds * Double(item.audio.count) + decay))
                    guard !Task.isCancelled, run == playbackRun else { return }
                    controller.stopLearningAudio(owner: captureOwner)
                    feedback = "Preparing microphone"
                    await controller.requestCapture(for: captureOwner, workload: selection.usesChordInput ? .chord : .pitch)
                    guard !Task.isCancelled, run == playbackRun else { return }
                    feedback = "Play the reference pitch"
                    pitchReady = true
                }
            }
            catch where !Task.isCancelled {
                playingChordReference = false
                self.error = error.localizedDescription
            }
            catch {}
        }
    }
}

struct PracticeJournalView: View {
    @State private var journal = PracticeJournal.shared
    @AppStorage("recordsPracticeJournal") private var recordsPractice = true
    @State private var confirmsClear = false
    @State private var confirmsResetReview = false
    @State private var exporting = false
    @State private var export = Export(data: Data())
    @State private var type = UTType.json
    @State private var error: String?

    var body: some View {
        ToolkitPage(title: "Practice Journal") {
            ToolkitSection(title: "Activity") {
                Toggle("Save completed sessions", isOn: $recordsPractice)
                LabeledContent("Today", value: total(since: Calendar.current.startOfDay(for: .now)))
                LabeledContent("This week", value: total(since: Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now))
                HStack {
                    Button("Export JSON") { prepare(journal.exportJSON(), as: .json) }
                    Button("Export CSV") { prepare(journal.exportCSV(), as: .commaSeparatedText) }
                    Button("Clear", role: .destructive) { confirmsClear = true }
                }.disabled(journal.sessions.isEmpty && journal.games.isEmpty && journal.review.skills.isEmpty)
                Button("Reset review progress", role: .destructive) { confirmsResetReview = true }
                    .disabled(journal.review.skills.isEmpty)
                if let error { Text(error) }
            }
            ForEach(GameHistoryEntry.Game.allCases) { game in
                let entries = journal.games.filter { $0.game == game }
                if !entries.isEmpty {
                    ToolkitSection(title: LocalizedStringKey(game.rawValue)) {
                        ForEach(entries) { entry in
                            LabeledContent(entry.configuration, value: "\(entry.correct)/\(entry.total) · \(entry.skipped) skipped")
                            Text(entry.date, format: .dateTime.month().day().hour().minute()).font(.caption)
                        }
                    }
                }
            }
            ForEach(LearningMode.allCases) { mode in
                let sessions = journal.sessions.filter { $0.mode == mode }
                if !sessions.isEmpty {
                    ToolkitSection(title: LocalizedStringKey(mode.rawValue)) {
                        let answered = sessions.reduce(0) { $0 + $1.total }
                        let correct = sessions.reduce(0) { $0 + $1.correct }
                        if answered > 0 {
                            LabeledContent("Overall accuracy") {
                                Text(Double(correct) / Double(answered), format: .percent.precision(.fractionLength(0)))
                            }
                        }
                        let missed = Dictionary(grouping: sessions.flatMap(\.review), by: \.explanation)
                        if !missed.isEmpty {
                            Text("Frequently reviewed or skipped").tunerSectionTitle()
                            ForEach(Array(missed.keys.sorted {
                                let left = missed[$0]?.count ?? 0
                                let right = missed[$1]?.count ?? 0
                                return left == right ? $0 < $1 : left > right
                            }.prefix(3)), id: \.self) { answer in
                                LabeledContent(answer, value: "\(missed[answer]?.count ?? 0)")
                            }
                        }
                        ForEach(sessions) { session in
                            LabeledContent {
                                Text("\(session.correct)/\(session.total) · \(session.skipped) skipped")
                            } label: {
                                Text(session.date, format: .dateTime.month().day().hour().minute())
                            }
                        }
                    }
                }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .confirmationDialog("Clear all saved practice sessions?", isPresented: $confirmsClear) {
            Button("Clear all", role: .destructive) { journal.clear() }
        }
        .confirmationDialog("Reset review progress?", isPresented: $confirmsResetReview) {
            Button("Reset review", role: .destructive) { journal.resetReview() }
        }
        .fileExporter(isPresented: $exporting, document: export, contentType: type, defaultFilename: "Practice Journal") { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
        }
    }

    private func total(since date: Date) -> String {
        let seconds = journal.sessions.filter { $0.date >= date }.reduce(0.0) { $0 + $1.seconds }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    private func prepare(_ data: Data?, as type: UTType) {
        guard let data else { return }
        export = Export(data: data)
        self.type = type
        exporting = true
    }

    private struct Export: FileDocument {
        static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
        let data: Data
        init(data: Data) { self.data = data }
        init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
    }
}
