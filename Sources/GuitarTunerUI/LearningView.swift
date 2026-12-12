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
    @State private var guitarChordAudio = false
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
    @State private var feedbackStarted: ContinuousClock.Instant?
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
    @State private var chordAttackGate = ChordAttackGate()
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
                    Text(ToolkitStrings.text("Session complete")).font(.system(.title, design: .rounded).weight(.semibold))
                    Text(ToolkitStrings.format("%@ / %@ correct · %@ skipped", result.correct.formatted(), result.total.formatted(), result.skipped.formatted()))
                    if result.total > 0 {
                        Text(Double(result.correct) / Double(result.total), format: .percent.precision(.fractionLength(0)))
                    }
                    let errors = Dictionary(grouping: result.review, by: \.explanation)
                    ForEach(errors.keys.sorted(), id: \.self) { key in
                        Text(ToolkitStrings.format("%@ · %@ to review", ToolkitStrings.text(key), (errors[key]?.count ?? 0).formatted()))
                    }
                    if assisted > 0 { Text(ToolkitStrings.format("%@ correct with a hint", assisted.formatted())) }
                    if !confirmationTimes.isEmpty {
                        Text(ToolkitStrings.format("Mean confirmation time: %.2f s", confirmationTimes.reduce(0, +) / Double(confirmationTimes.count)))
                    }
                    Button(ToolkitStrings.text("Practice again")) { generate() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                    Button(ToolkitStrings.text("Review missed questions")) { begin(result.review) }.disabled(result.review.isEmpty)
                    Button(ToolkitStrings.text("Setup")) { reset() }
                } else if questions.indices.contains(index) {
                    session(questions[index])
                } else {
                    setup
                }
                if let error { Text(ToolkitStrings.text(error)).foregroundStyle(.secondary) }
            }
            .buttonStyle(ToolkitButtonStyle())
        }
        .toggleStyle(ToolkitToggleStyle())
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
        .task(id: activeSince != nil && feedbackStarted != nil ? run : nil) {
            guard activeSince != nil, feedbackStarted != nil else { return }
            let token = run
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard !Task.isCancelled, token == run, activeSince != nil else { return }
            advance()
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(ToolkitStrings.text("Activity")).tunerSectionTitle()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(modes) { mode in
                    Button {
                        selection = mode
                    } label: {
                        HStack {
                            Text(ToolkitStrings.text(mode.rawValue))
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(ToolkitButtonStyle(prominent: mode == selection))
                    .accessibilityAddTraits(mode == selection ? .isSelected : [])
                }
            }.disabled(generating)
            Divider()
            Text(ToolkitStrings.text("Difficulty")).tunerSectionTitle()
            ToolkitChoiceGroup(title: "Difficulty", selection: $difficulty, values: LearningDifficulty.allCases) { Text(ToolkitStrings.text($0.rawValue.capitalized)) }
            if [.name, .shape, .memory, .build].contains(selection) {
                Picker(ToolkitStrings.text("What to practise"), selection: $chordScope) {
                    Text(ToolkitStrings.text("Chords for this level")).tag(0)
                    Text("C, G, D and Em").tag(1)
                    Text(ToolkitStrings.text("Favorites")).tag(2)
                }
            }
            if selection.usesChordInput {
                DisclosureGroup(ToolkitStrings.text("Choose chords")) {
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
                     ToolkitStrings.format("Selected chords: %@", selectedChords.count.formatted())).foregroundStyle(.secondary)
            }
            if selection == .name { Toggle(ToolkitStrings.text("Mix naming and shape questions"), isOn: $mixedChordQuiz) }
            if selection == .rhythm { Toggle(ToolkitStrings.text("Listen and tap back"), isOn: $tapRhythm) }
            if LearningQuestions.offersGuitarChordAudio(for: selection, difficulty: difficulty, tuning: controller.preset) {
                ToolkitChoiceGroup(title: "Chord sound", selection: $guitarChordAudio, values: [false, true]) {
                    Text(ToolkitStrings.text($0 ? "Guitar" : "Neutral"))
                }
            }
            if selection == .pitchMatch {
                Picker(ToolkitStrings.text("Pitch tolerance"), selection: $pitchTolerance) {
                    ForEach([10, 15, 25, 50], id: \.self) { Text("\($0)¢").tag($0) }
                }
                Text(ToolkitStrings.format("Targets use the first six positions of %@, relative to capo.", controller.preset.name))
                    .foregroundStyle(.secondary)
            }
            if !selection.usesMicrophone {
                Picker(ToolkitStrings.text("Study strategy"), selection: $strategy) {
                    ForEach(PracticeReview.Strategy.allCases) { Text(ToolkitStrings.text($0.rawValue)).tag($0) }
                }
            }
            Text(ToolkitStrings.text("Questions")).tunerSectionTitle()
            ToolkitChoiceGroup(title: "Questions", selection: $count, values: [5, 10, 20]) { Text(String($0)) }
            if selection == .interval {
                Picker(ToolkitStrings.text("Direction"), selection: $intervalStyle) {
                    Text(ToolkitStrings.text("Ascending")).tag(0)
                    Text(ToolkitStrings.text("Descending")).tag(1)
                    Text(ToolkitStrings.text("Harmonic")).tag(2)
                    Text(ToolkitStrings.text("Mixed")).tag(3)
                }
            }
            if selection == .switching {
                Text(ToolkitStrings.text("Experimental. Time is measured from the prompt to confirmation."))
                    .foregroundStyle(.secondary)
            }
            if selection == .pitchMatch {
                Slider(value: $decay, in: 0.25...1.5, step: 0.05) { Text(ToolkitStrings.text("Playback decay")) }
                Text(ToolkitStrings.format("Playback decay: %.2f s", decay))
            }
            if selection == .sharpFlat {
                Picker(ToolkitStrings.text("Offset"), selection: $cents) {
                    Text(ToolkitStrings.text("Use difficulty")).tag(0.0)
                    ForEach([5.0, 10, 20, 35, 50], id: \.self) { Text("\(Int($0))¢").tag($0) }
                }
            }
            Toggle(ToolkitStrings.text("Show elapsed time"), isOn: $timed)
            Button(ToolkitStrings.text("Start")) { generate() }.buttonStyle(ToolkitButtonStyle(prominent: true)).disabled(generating)
            if generating { ProgressView(ToolkitStrings.text("Generating questions…")) }
            let missed = PracticeJournal.shared.sessions.filter { session in
                guard session.mode == selection, session.difficulty == difficulty else { return false }
                if modes == LearningMode.earTraining { return true }
                return session.tuning == controller.preset && session.capo == controller.capoFret
            }.flatMap(\.review)
            if !missed.isEmpty {
                Button(ToolkitStrings.text("Practice review questions")) {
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
                Text(ToolkitStrings.format("Question %@ of %@", (index + 1).formatted(), questions.count.formatted())).tunerSectionTitle().monospacedDigit()
                Spacer()
                if timed, activeSince != nil, feedbackStarted == nil {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(Duration.seconds(elapsed), format: .time(pattern: .minuteSecond))
                            .monospacedDigit()
                    }
                } else if timed {
                    Text(Duration.seconds(elapsed), format: .time(pattern: .minuteSecond))
                        .monospacedDigit()
                }
                Button(ToolkitStrings.text(activeSince == nil ? "Resume" : "Pause")) {
                    if activeSince == nil { resume() } else { pause() }
                }
                Button(ToolkitStrings.text("Exit")) { reset() }
            }
            ProgressView(value: Double(index), total: Double(questions.count))
                .tint(TunerTheme.accent)
            if activeSince != nil {
                if selection == .play, let diagram = item.diagram {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ToolkitStrings.text("Play the Chord"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(item.explanation)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        if controller.capoFret > 0 {
                            Text(ToolkitStrings.format("%@ shape", diagram.name))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(localizedPrompt(item))
                    .accessibilityAddTraits(.isHeader)
                } else {
                    Text(selection == .memory && memoryVisible ? ToolkitStrings.text("Memorize this shape") : localizedPrompt(item)).toolkitPageTitle()
                }
                if let diagram = item.diagram, selection.usesChordInput ? showShape : selection != .memory || memoryVisible {
                    ChordDiagramView(voicing: diagram, revealsName: false)
                        .frame(height: 180).frame(maxWidth: .infinity).tunerInset()
                }
                if memoryVisible {
                    Button(ToolkitStrings.text("Ready")) { memoryVisible = false }
                        .buttonStyle(ToolkitButtonStyle(prominent: true))
                } else if selection == .memory, answer == nil {
                    Button(ToolkitStrings.text(memoryHint ? "Look again · assisted" : "Show shape as a hint")) {
                        memoryHint = true
                        memoryVisible = true
                    }
                }
                if selection == .switching, questions.indices.contains(index + 1) {
                    Text(ToolkitStrings.format("Next · %@", questions[index + 1].explanation)).foregroundStyle(.secondary)
                }
                if !item.audio.isEmpty {
                    HStack {
                        Button(ToolkitStrings.text("Play / replay"), systemImage: "speaker.wave.2") { play(item) }
                            .disabled(feedbackStarted != nil)
                        Slider(value: $volume, in: 0...1) { Text(ToolkitStrings.text("Volume")) }.frame(maxWidth: 140)
                    }
                }
                if selection.usesMicrophone {
                    Text(ToolkitStrings.text(feedbackStarted != nil ? feedback : controller.status.message ?? feedback))
                    if selection.usesChordInput {
                        Toggle(ToolkitStrings.text("Show shape"), isOn: $showShape)
                        if let diagram = item.diagram {
                            Button(ToolkitStrings.text("Hear reference chord"), systemImage: "speaker.wave.2") {
                                play(LearningQuestion.chordReference(diagram, capo: controller.capoFret))
                            }
                            .disabled(playingChordReference || feedbackStarted != nil)
                        }
                    }
                    if controller.status == .permissionDenied {
                        Button(ToolkitStrings.text("Retry microphone access")) { Task { await controller.requestCapture(for: captureOwner, workload: selection.usesChordInput ? .chord : .pitch) } }
                    }
                }
                if let offsets = item.tapOffsets {
                    Text(ToolkitStrings.format("%@ / %@ taps", tapTimes.count.formatted(), offsets.count.formatted()))
                    Button(ToolkitStrings.text("Tap")) {
                        tapTimes.append(ProcessInfo.processInfo.systemUptime)
                        if tapTimes.count == offsets.count {
                            submit(RhythmTaps.matches(tapTimes, offsets: offsets,
                                                     beatSeconds: item.beatSeconds) ? 0 : -1, for: item)
                        }
                    }
                    .disabled(!canTapRhythm || answer != nil)
                    Button(ToolkitStrings.text("Clear taps")) { tapTimes = [] }.disabled(answer != nil || tapTimes.isEmpty)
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
                        Button(ToolkitStrings.text("Check notes")) { submit(buildNotes == required ? 0 : -1, for: item) }
                            .disabled(buildNotes.isEmpty)
                    } else {
                        let missing = required.subtracting(buildNotes).sorted().map(noteName)
                        let extra = buildNotes.subtracting(required).sorted().map(noteName)
                        if !missing.isEmpty { Text(ToolkitStrings.format("Missing: %@", missing.joined(separator: ", "))) }
                        if !extra.isEmpty { Text(ToolkitStrings.format("Extra: %@", extra.joined(separator: ", "))) }
                    }
                } else if !memoryVisible {
                    if item.shapes.isEmpty {
                        ForEach(item.choices.indices, id: \.self) { option in
                            Button { submit(option, for: item) } label: {
                                HStack {
                                    Text(localizedAnswer(item.choices[option]))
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
                                        Text(localizedAnswer(item.choices[option]))
                                        ChordDiagramView(voicing: item.shapes[option], revealsName: false).frame(height: 145)
                                    }
                                }
                                .disabled(answer != nil)
                            }
                        }
                    }
                }
                if let answer {
                    if answer != item.correct { Text(ToolkitStrings.text("Incorrect")).fontWeight(.semibold) }
                    Text(ToolkitStrings.format(answer == item.correct ? "Correct · %@" : "Answer · %@", localizedAnswer(item.explanation)))
                        .fontWeight(.semibold)
                    if [.name, .shape, .memory].contains(selection),
                       let voicing = item.diagram ?? (item.shapes.indices.contains(item.correct) ? item.shapes[item.correct] : nil) {
                        DisclosureGroup(ToolkitStrings.text("Show chord notes and fingering")) {
                            Text(voicing.notes.map {
                                Note(midiNumber: $0.midiNumber + controller.capoFret).description()
                            }.joined(separator: ", "))
                            AlternateVoicingsView(voicing: voicing)
                        }
                    }
                } else if feedbackStarted == nil {
                    Button(ToolkitStrings.text("Skip")) {
                        guard feedbackStarted == nil, activeSince != nil,
                              questions.indices.contains(index), questions[index] == item else { return }
                        skipped += 1
                        recordAttempt(.skipped, item: item)
                        review.append(item)
                        advance()
                    }
                }
            } else {
                Text(ToolkitStrings.text("Paused")).font(.title2)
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
        let duration = activeSince.duration(to: feedbackStarted ?? .now).components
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
        let guitarChordAudio = guitarChordAudio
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
                                   chordRange: range, mixedChordQuiz: mixedChordQuiz, tapRhythm: tapRhythm,
                                   guitarChordAudio: guitarChordAudio, seed: UInt64.random(in: .min ... .max))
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
        let now = ContinuousClock.now
        activeSince = now
        if feedbackStarted != nil { feedbackStarted = now }
        run = UUID()
    }

    private func checkPerformance() {
        guard activeSince != nil, feedbackStarted == nil, !playingChordReference,
              controller.isRunning, questions.indices.contains(index) else { return }
        let item = questions[index]
        let chord = selection == .play ? item.diagram?.chordPitchClasses : nil
        let rms = controller.reading.rms
        let canAnswer = chord.map { chordAttackGate.allowsAnswer(for: $0, rms: rms) } ?? true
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
        } else if selection == .play, item.matchesDetectedChord(controller.chordDetection, capo: controller.capoFret) {
            outcome = "Correct"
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
        if outcome == "Correct", !canAnswer {
            feedback = "Strum the chord again"
            return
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
        if selection != .play {
            guard let evidenceStart else { self.evidenceStart = .now; return }
            guard evidenceStart.duration(to: .now) >= .milliseconds(300) else { return }
        }
        if selection != .play { feedbackStarted = .now }
        if let chord { chordAttackGate.consume(chord, rms: rms) }
        correct += 1
        recordAttempt(.correct, item: item)
        if selection == .switching { confirmationTimes.append(elapsed - questionStarted) }
        if selection == .play { advance() }
    }

    private func submit(_ option: Int, for item: LearningQuestion) {
        guard feedbackStarted == nil, activeSince != nil, questions.indices.contains(index),
              questions[index] == item else { return }
        feedbackStarted = .now
        stopAudio()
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

    private func localizedAnswer(_ answer: String) -> String {
        if selection == .quality || selection == .hear {
            if answer == "Major" { return ToolkitStrings.text("Major triad") }
            if answer == "Minor" { return ToolkitStrings.text("Minor triad") }
        }
        return ToolkitStrings.text(answer)
    }

    private func localizedPrompt(_ item: LearningQuestion) -> String {
        guard let key = item.promptKey, let arguments = item.promptArguments else {
            return ToolkitStrings.text(item.prompt)
        }
        return ToolkitStrings.format(key, arguments: arguments.map { $0 as CVarArg })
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
        if feedbackStarted != nil {
            seconds = questionStarted
            activeSince = .now
            feedbackStarted = nil
        }
        waitingForSilence = selection.requiresSilenceBeforeAnswer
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
        chordAttackGate = ChordAttackGate()
        questions = []
        retriedSkills = []
        result = nil
        answer = nil
        feedbackStarted = nil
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
        waitingForSilence = selection.requiresSilenceBeforeAnswer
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
            waitingForSilence = selection.requiresSilenceBeforeAnswer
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
                    try await Task.sleep(for: .seconds(item.audioDuration))
                    guard !Task.isCancelled, run == playbackRun else { return }
                    controller.stopLearningAudio(owner: captureOwner)
                    if selection == .play {
                        // Let the captured reference leave the chroma window before scoring again.
                        let range = ChromaAnalyzer.midiRange(for: controller.preset, capoFret: controller.capoFret)
                        let samples = ChromaAnalyzer.recommendedWindowSize(forFirstMIDINote: range.lowerBound)
                        let sampleRate = controller.sampleRate > 0 ? controller.sampleRate : 44_100
                        try await Task.sleep(for: .seconds(Double(samples) / sampleRate + 0.1))
                        guard !Task.isCancelled, run == playbackRun else { return }
                    }
                    playingChordReference = false
                    feedback = waitingForSilence ? "Mute the strings, then play" : "Listening…"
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
                Toggle(ToolkitStrings.text("Save completed sessions"), isOn: $recordsPractice)
                LabeledContent(ToolkitStrings.text("Today"), value: total(since: Calendar.current.startOfDay(for: .now)))
                LabeledContent(ToolkitStrings.text("This week"), value: total(since: Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now))
                HStack {
                    Button(ToolkitStrings.text("Export JSON")) { prepare(journal.exportJSON(), as: .json) }
                    Button(ToolkitStrings.text("Export CSV")) { prepare(journal.exportCSV(), as: .commaSeparatedText) }
                    Button(ToolkitStrings.text("Clear"), role: .destructive) { confirmsClear = true }
                }.disabled(journal.sessions.isEmpty && journal.games.isEmpty && journal.review.skills.isEmpty)
                Button(ToolkitStrings.text("Reset review progress"), role: .destructive) { confirmsResetReview = true }
                    .disabled(journal.review.skills.isEmpty)
                if let error { Text(error) }
            }
            ForEach(GameHistoryEntry.Game.allCases) { game in
                let entries = journal.games.filter { $0.game == game }
                if !entries.isEmpty {
                    ToolkitSection(title: LocalizedStringKey(game.rawValue)) {
                        ForEach(entries) { entry in
                            LabeledContent(entry.configuration, value: ToolkitStrings.format("%@ / %@ correct · %@ skipped", entry.correct.formatted(), entry.total.formatted(), entry.skipped.formatted()))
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
                            LabeledContent(ToolkitStrings.text("Overall accuracy")) {
                                Text(Double(correct) / Double(answered), format: .percent.precision(.fractionLength(0)))
                            }
                        }
                        let missed = Dictionary(grouping: sessions.flatMap(\.review), by: \.explanation)
                        if !missed.isEmpty {
                            Text(ToolkitStrings.text("Frequently reviewed or skipped")).tunerSectionTitle()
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
                                Text(ToolkitStrings.format("%@ / %@ correct · %@ skipped", session.correct.formatted(), session.total.formatted(), session.skipped.formatted()))
                            } label: {
                                Text(session.date, format: .dateTime.month().day().hour().minute())
                            }
                        }
                    }
                }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .toggleStyle(ToolkitToggleStyle())
        .confirmationDialog(ToolkitStrings.text("Clear all saved practice sessions?"), isPresented: $confirmsClear) {
            Button(ToolkitStrings.text("Clear all"), role: .destructive) { journal.clear() }
        }
        .confirmationDialog(ToolkitStrings.text("Reset review progress?"), isPresented: $confirmsResetReview) {
            Button(ToolkitStrings.text("Reset review"), role: .destructive) { journal.resetReview() }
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
