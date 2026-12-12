import GuitarTunerKit
import SwiftUI

/// Chord library and listening practice for the current tuning.
public struct ChordPracticeView: View {
    @State private var captureOwner = UUID()
    @Bindable public var controller: TunerController
    @State private var chordQuery = ""
    private var quick: QuickSelections { .shared }
    private var chordChoice: ChordChoice { ChordChoice(root: selectedRoot, quality: selectedQuality) }
    @State private var selectedRoot: NoteName = .c
    @State private var selectedQuality: ChordQuality = .major
    @State private var voicings: [ChordVoicing] = []
    @State private var selectedIndex = 0
    @State private var isSearching = false
    @State private var showFingers = false
    public init(controller: TunerController) { self.controller = controller }

    private var selectedVoicing: ChordVoicing? {
        voicings.indices.contains(selectedIndex) ? voicings[selectedIndex] : nil
    }

    // Open-string pitches include the capo, so generated chord names and heard notes are
    // concert pitch. The diagram's fret numbers are measured from the capo.
    private var soundingTuning: TuningPreset {
        let preset = controller.preset
        return TuningPreset(id: preset.id, name: preset.name, instrument: preset.instrument,
                            strings: preset.strings(capoFret: controller.capoFret))
    }

    private var searchKey: String {
        "\(selectedRoot.rawValue)-\(selectedQuality.rawValue)-\(controller.capoFret)-" +
        soundingTuning.strings.map { String($0.midiNumber) }.joined(separator: ",")
    }

    public var body: some View {
        ZStack {
            TunerTheme.background
            #if os(macOS)
            macLayout
            #else
            ScrollView {
                VStack(spacing: 16) {
                    header
                    chordPicker
                    if isSearching {
                        ProgressView("Finding shapes…").tunerCard()
                    } else if let voicing = selectedVoicing {
                        diagramCard(voicing)
                        LiveChordCard(controller: controller, voicing: voicing)
                        ChordShapeCheckPanel(controller: controller, voicing: voicing).id(voicing)
                    } else {
                        Text(controller.preset.isChromatic
                             ? "Select a tuning with fixed strings on the Tuner page to find chord shapes."
                             : "No shape found within the current search limits. Try another chord or tuning.")
                            .foregroundStyle(.secondary).tunerCard()
                    }
                }
                .padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            #endif
        }
        .task { await controller.requestCapture(for: captureOwner, workload: .chord) }
        .task(id: searchKey) { await searchShapes() }
        .onChange(of: chordChoice) { _, choice in quick.remember(chord: choice) }
        .onChange(of: selectedIndex) { _, _ in selectShape() }
        .onDisappear {
            controller.stopPracticeReference(owner: captureOwner)
            controller.practiceTarget = nil
            controller.releaseCapture(for: captureOwner)
        }
    }

    #if os(macOS)
    private var macLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            HStack(spacing: 12) {
                Picker("Root", selection: $selectedRoot) {
                    ForEach(NoteName.allCases, id: \.self) { root in
                        Text(root.sharpName).tag(root)
                    }
                }
                .frame(maxWidth: 160)
                Picker("Quality", selection: $selectedQuality) {
                    ForEach(ChordQuality.allCases) { quality in
                        Text(quality.displayName).tag(quality)
                    }
                }
                .frame(maxWidth: 260)
                Spacer()
            }
            if isSearching {
                ProgressView("Finding shapes…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let voicing = selectedVoicing {
                HStack(alignment: .top, spacing: 16) {
                    diagramCard(voicing)
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 16) {
                        LiveChordCard(controller: controller, voicing: voicing)
                        ChordShapeCheckPanel(controller: controller, voicing: voicing).id(voicing)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                Text(controller.preset.isChromatic
                     ? "Select a tuning with fixed strings on the Tuner page to find chord shapes."
                     : "No shape found within the current search limits. Try another chord or tuning.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    #endif

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("Chord practice").toolkitPageTitle()
                Text("\(controller.preset.name) · \(soundingTuning.noteSummary)")
                    .font(.caption).foregroundStyle(.secondary)
                if controller.capoFret > 0 {
                    Text("Capo \(controller.capoFret): frets are relative to the capo; chord names are sounding pitches.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !controller.isRunning {
                Button("Listen") { Task { await controller.requestCapture(for: captureOwner, workload: .chord) } }.buttonStyle(ToolkitButtonStyle(prominent: true))
            }
        }
    }

    private func chordButtons(_ choices: [ChordChoice]) -> some View {
        ForEach(choices) { choice in
            Button(choice.name) {
                selectedRoot = choice.root
                selectedQuality = choice.quality
                quick.remember(chord: choice)
            }
        }
    }

    private var chordPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose a chord").tunerSectionTitle()
            HStack {
                TextField("Search chord names", text: $chordQuery)
                Menu("Quick chords") {
                    Section("Favorites") { chordButtons(quick.favoriteChords) }
                    Section("Recent") { chordButtons(quick.recentChords) }
                }
                Button(quick.favoriteChords.contains(chordChoice) ? "Unfavorite" : "Favorite") {
                    quick.toggleFavorite(chord: chordChoice)
                }
            }
            if !chordQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                let search = chordQuery.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(of: "b", with: "♭")
                let matches = NoteName.allCases.flatMap { root in
                    ChordQuality.allCases.map { ChordChoice(root: root, quality: $0) }
                }.filter { choice in
                    choice.name.localizedCaseInsensitiveContains(search) ||
                    (choice.root.flatName + choice.quality.symbol).localizedCaseInsensitiveContains(search)
                }
                if matches.isEmpty { Text("No matching chords").foregroundStyle(.secondary) }
                else { Menu("Search results") { chordButtons(Array(matches.prefix(30))) } }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(NoteName.allCases, id: \.self) { root in
                        Button(root.sharpName) { selectedRoot = root }
                            .buttonStyle(ToolkitButtonStyle())
                            .tint(root == selectedRoot ? TunerTheme.accent : .secondary)
                    }
                }
            }
            Picker("Quality", selection: $selectedQuality) {
                ForEach(ChordQuality.allCases) { quality in
                    Text(quality.displayName).tag(quality)
                }
            }
        }.tunerCard()
    }

    private func diagramCard(_ voicing: ChordVoicing) -> some View {
        let fingering = ChordVoicingSearch.fingering(for: voicing)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(voicing.name).font(.system(size: 32, weight: .semibold, design: .rounded))
                Text(voicing.quality.displayName).foregroundStyle(.secondary)
                Spacer()
                Text("Shape \(selectedIndex + 1) of \(voicings.count)").font(.caption)
            }
            HStack {
                Button("Previous") { selectedIndex -= 1 }.disabled(selectedIndex == 0)
                Button("Next") { selectedIndex += 1 }.disabled(selectedIndex + 1 >= voicings.count)
                Spacer()
                Text(voicing.baseFret > 1 ? "Fret \(voicing.baseFret)" : "Open position")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ChordDiagramView(voicing: voicing, fingerNumbers: showFingers ? fingering?.fingers : nil,
                barres: showFingers ? (fingering?.barres ?? []) : [])
                .frame(maxWidth: .infinity)
            if fingering != nil {
                Toggle("Show suggested fingers", isOn: $showFingers)
                if showFingers {
                    Text(fingering?.source == .community
                         ? "Community reference · 1 index, 2 middle, 3 ring, 4 little. Adjust for your hand."
                         : "Estimated fingering · 1 index, 2 middle, 3 ring, 4 little. Check that it is comfortable.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("No fingering suggestion is available for this shape.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Candidate shapes are based on note and fret limits; check that each one is comfortable to play.")
                .font(.caption).foregroundStyle(.secondary)
            Button { controller.playPracticeChord(capoFret: 0, owner: captureOwner) } label: {
                Label("Hear this chord", systemImage: "speaker.wave.2.fill")
            }.buttonStyle(ToolkitButtonStyle(prominent: true))
        }.tunerCard()
    }

    @MainActor private func searchShapes() async {
        isSearching = true
        voicings = []
        controller.practiceTarget = nil
        let root = selectedRoot
        let quality = selectedQuality
        let tuning = soundingTuning
        let job = Task.detached(priority: .userInitiated) {
            ChordVoicingSearch.find(root: root, quality: quality, tuning: tuning)
        }
        let result = await withTaskCancellationHandler {
            await job.value
        } onCancel: {
            job.cancel()
        }
        guard !Task.isCancelled else { return }
        voicings = result
        selectedIndex = 0
        isSearching = false
        selectShape()
    }

    private func selectShape() {
        controller.practiceTarget = selectedVoicing
    }
}

/// Limits rapid chroma updates to the listening card instead of rebuilding the chord library.
private struct LiveChordCard: View {
    var controller: TunerController
    var voicing: ChordVoicing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Notes heard in the chord").tunerSectionTitle()
                Spacer()
                if controller.chordDetection.evidence == .probable,
                   let best = controller.chordDetection.best {
                    Text("\(best.name) · \(Int((controller.chordDetection.confidence * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                } else {
                    Text(provisionalDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ChromaBarView(chroma: controller.chroma, expectedPitchClasses: voicing.pitchClasses)
            if let evaluation = controller.chordEvaluation {
                Text(evaluation.summary).font(.callout)
            } else {
                Text("Strum the chord and let it ring.").font(.callout).foregroundStyle(.secondary)
            }
            Text("This detects note names across the chord, not which string played them. Harmonics and room noise can affect the result.")
                .font(.caption).foregroundStyle(.secondary)
        }.tunerCard()
    }

    private var provisionalDescription: String {
        let detection = controller.chordDetection
        switch detection.evidence {
        case .noSignal:
            return "Listening…"
        case .insufficientEvidence:
            return "Not enough notes to name a chord"
        case .tentative:
            if let candidate = detection.leadingCandidate {
                return "Possibly \(candidate.name) · weak match"
            }
            return "Uncertain chord"
        case .probable:
            return "Listening…"
        }
    }
}

/// Only this panel observes fast pitch readings. The chord diagram and library are stable.
private struct ChordShapeCheckPanel: View {
    let controller: TunerController
    let voicing: ChordVoicing

    @State private var capture = ShapeCapture()
    @State private var shapeStatus: ShapeStatus?
    @State private var checkedString: Int?
    @State private var checkStarted: TimeInterval = 0
    @State private var checkedPitch: Double?
    @State private var checkReady = false

    // Acquisition changes each frame. Publish just the fields the panel draws.
    private final class ShapeCapture {
        var check: ChordShapeCheck?
    }

    private struct ShapeStatus: Equatable {
        let completed: Int
        let total: Int
        let current: ChordShapeCheck.Step?
        let wrong: Note?

        init(_ check: ChordShapeCheck) {
            completed = check.completed
            total = check.steps.count
            current = check.current
            wrong = check.heardWrongNote
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ToolkitStrings.text("Check chord shape")).tunerSectionTitle()
            if let shapeStatus {
                ProgressView(value: Double(shapeStatus.completed), total: Double(max(1, shapeStatus.total)))
                    .accessibilityValue("\(shapeStatus.completed) / \(shapeStatus.total)")
                if let current = shapeStatus.current {
                    Text(ToolkitStrings.format("Pluck string %@ · %@", current.stringNumber.formatted(),
                                                current.note.description()))
                        .font(.headline)
                    if let wrong = shapeStatus.wrong {
                        Text(ToolkitStrings.format("Heard %@. Pluck %@ again.", wrong.description(),
                                                    current.note.description()))
                            .foregroundStyle(.secondary)
                    }
                    Button(ToolkitStrings.text("Cancel")) { stopShapeCheck() }
                } else {
                    Text(ToolkitStrings.format("All %@ expected pitches matched", shapeStatus.total.formatted()))
                        .foregroundStyle(TunerTheme.inTune)
                    Button(ToolkitStrings.text("Check again")) { startShapeCheck() }
                        .disabled(!controller.isRunning)
                }
            } else {
                Button(ToolkitStrings.text("Start shape check")) { startShapeCheck() }
                    .buttonStyle(ToolkitButtonStyle(prominent: true))
                    .disabled(!controller.isRunning || voicing.soundingStringCount == 0)
            }
            DisclosureGroup(ToolkitStrings.text("Check one string")) { manualCheck }
            Text(ToolkitStrings.text("Checks the expected pitches in order. The microphone cannot tell apart strings playing the same pitch."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .buttonStyle(ToolkitButtonStyle())
        .tunerCard()
        .onChange(of: controller.reading) { _, reading in updateChecks(reading) }
        .onChange(of: controller.isRunning) { _, running in
            if !running { stopShapeCheck(); resetManualCheck() }
        }
        .onChange(of: controller.referencePitch) { _, _ in
            stopShapeCheck()
            resetManualCheck()
        }
    }

    private func startShapeCheck() {
        resetManualCheck()
        let check = ChordShapeCheck(voicing: voicing, referencePitch: controller.referencePitch,
            startedAt: Date.timeIntervalSinceReferenceDate, initialRMS: controller.reading.rms)
        capture.check = check
        shapeStatus = ShapeStatus(check)
    }

    private func stopShapeCheck() {
        capture.check = nil
        shapeStatus = nil
    }

    private func resetManualCheck() {
        checkedString = nil
        checkedPitch = nil
        checkReady = false
    }

    private func updateChecks(_ reading: TunerReading) {
        let playback = controller.hasPlaybackInterference(at: reading.timestamp)
        if var check = capture.check, check.current != nil {
            check.ingest(reading, playback: playback)
            capture.check = check
            let status = ShapeStatus(check)
            if shapeStatus != status { shapeStatus = status }
        }
        guard checkedString != nil, reading.timestamp - checkStarted > 0.25 else { return }
        if playback {
            checkReady = false
            return
        }
        if reading.rms < reading.gate {
            checkReady = true
            return
        }
        guard checkReady, !reading.isHeld, reading.clarity >= 0.55, let frequency = reading.frequency,
              frequency.isFinite, frequency > 0 else { return }
        checkedPitch = frequency
    }

    private var manualCheck: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Select a sounding string, mute all strings briefly, then pluck only that string while holding the shape.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(Array(voicing.frets.indices), id: \.self) { index in
                        if let note = voicing.note(forStringIndex: index) {
                            Button("\(voicing.frets.count - index): \(note.description())") {
                                stopShapeCheck()
                                checkedString = index
                                checkedPitch = nil
                                checkReady = false
                                checkStarted = Date.timeIntervalSinceReferenceDate
                            }
                            .buttonStyle(ToolkitButtonStyle())
                            .tint(checkedString == index ? TunerTheme.accent : .secondary)
                        }
                    }
                }
            }
            if let index = checkedString, let expected = voicing.note(forStringIndex: index) {
                if let pitch = checkedPitch {
                    let target = NoteMath.frequency(of: expected, referencePitch: controller.referencePitch)
                    let cents = NoteMath.cents(from: pitch, to: target)
                    if abs(cents) <= 35 {
                        Text("Pitch matches \(expected.description()) (\(Int(cents.rounded())) ¢).")
                            .foregroundStyle(TunerTheme.inTune)
                    } else {
                        let heard = NoteMath.nearestNote(forFrequency: pitch, referencePitch: controller.referencePitch)?.note.description() ?? "—"
                        Text("Heard \(heard); expected \(expected.description()). Try plucking again.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(checkReady ? "Waiting for string \(voicing.frets.count - index) · \(expected.description())…" : "Mute the strings briefly, then pluck string \(voicing.frets.count - index).")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

}

/// Twelve pitch-class bars, highlighting notes the target chord needs.
public struct ChromaBarView: View {
    public var chroma: ChromaProfile
    public var expectedPitchClasses: Set<Int>
    public init(chroma: ChromaProfile, expectedPitchClasses: Set<Int>) {
        self.chroma = chroma
        self.expectedPitchClasses = expectedPitchClasses
    }
    public var body: some View {
        Canvas { context, size in
            let count = ChromaProfile.pitchClassCount
            let spacing: CGFloat = 4
            let slot = max(0, (size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            for pitchClass in 0..<count {
                let weight = chroma.weight(ofPitchClass: pitchClass)
                let expected = expectedPitchClasses.contains(pitchClass)
                let height = max(3, CGFloat(weight) * (size.height - 16))
                let x = CGFloat(pitchClass) * (slot + spacing)
                let rect = CGRect(x: x, y: size.height - 16 - height, width: slot, height: height)
                let color = expected ? TunerTheme.inTune.opacity(weight >= 0.3 ? 1 : 0.25) : TunerTheme.accent.opacity(0.35)
                context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(color))
                let label = Text(NoteName(rawValue: pitchClass)?.sharpName ?? "?")
                    .font(.system(size: 8, weight: expected ? .semibold : .regular, design: .rounded))
                context.draw(label, at: CGPoint(x: x + slot / 2, y: size.height - 6))
            }
        }
        .frame(height: 62)
        .accessibilityLabel("Pitch class levels")
    }
}
