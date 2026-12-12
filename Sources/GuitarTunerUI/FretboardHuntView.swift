import Foundation
import GuitarTunerKit
import SwiftUI

struct FretboardHuntView: View {
    let controller: TunerController
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    private enum Mode: String, CaseIterable {
        case findAll = "Find All"
        case findOne = "Find a Note"
        case namePosition = "Name a Position"
    }

    @State private var mode = Mode.findAll
    @State private var promptedPosition: HuntRound.Position?
    @State private var positionGuess: Int?
    @State private var upperFret = 5
    @State private var lowerFret = 0
    @State private var pitchClasses: Set<Int> = [0, 2, 4, 5, 7, 9, 11]
    @State private var excludedStrings: Set<Int> = []
    @State private var octave: Int?
    @State private var showMarkers = true
    @State private var timed = false
    @State private var deadline: ContinuousClock.Instant?
    @State private var roundID = UUID()
    @State private var outcome: Outcome?
    @State private var frozenSeconds: Int64?
    @State private var nameMistakes = 0
    @AppStorage("recordsPracticeJournal") private var recordsPractice = true
    @State private var target: Int?
    @State private var round: HuntRound?
    @State private var bag: [Int] = []

    private enum Outcome { case correct, incorrect, expired }

    private var strings: [InstrumentString] {
        Array(controller.preset.strings(capoFret: controller.capoFret).reversed())
    }

    private var canAct: Bool { outcome == nil && (deadline.map { ContinuousClock.now < $0 } ?? true) }
    private var visibleStrings: [Int] { strings.indices.filter { !excludedStrings.contains($0) } }
    private var positions: [Int: Set<HuntRound.Position>] {
        HuntRound.positions(openNotes: strings.map(\.midiNumber), frets: lowerFret...upperFret,
                            strings: Set(visibleStrings), pitchClasses: pitchClasses, octave: octave)
    }

    var body: some View {
        ToolkitPage(title: "Fretboard Hunt") {
            Text(ToolkitStrings.format("%@ · Capo %@ · Frets %@–%@", controller.preset.name, controller.capoFret.formatted(), lowerFret.formatted(), upperFret.formatted()))
                .foregroundStyle(.secondary)
            if let round, let target {
                if let deadline {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(ToolkitStrings.format("Seconds left: %@", secondsLeft(until: deadline).formatted()))
                            .monospacedDigit()
                    }
                } else if let frozenSeconds {
                    Text(ToolkitStrings.format("Seconds left: %@", frozenSeconds.formatted())).monospacedDigit()
                }
                let note = Note(midiNumber: 60 + target).name.sharpName
                switch mode {
                case .findAll: Text(ToolkitStrings.format("Find every %@", note)).font(.title)
                case .findOne: Text(ToolkitStrings.format("Find a %@", note)).font(.title)
                case .namePosition: Text(ToolkitStrings.text("Name the marked position")).font(.title)
                }
                if mode != .namePosition {
                    HStack {
                        ToolkitMetric(title: "Found", value: "\(round.found.count) / \(mode == .findAll ? round.answers.count : 1)")
                        ToolkitMetric(title: "Mistakes", value: String(round.mistakes))
                    }.tunerCard(padding: 12)
                }
                ScrollView(.horizontal) {
                    Grid(alignment: .leading, horizontalSpacing: 4, verticalSpacing: 4) {
                        let frets = leftHanded ? Array((lowerFret...upperFret).reversed()) : Array(lowerFret...upperFret)
                        GridRow {
                            Text(ToolkitStrings.text("String"))
                            ForEach(frets, id: \.self) { Text(showMarkers ? String($0) : "").frame(minWidth: 44) }
                        }
                        ForEach(visibleStrings, id: \.self) { string in
                            GridRow {
                                Text(showMarkers ? strings[string].noteName : String(string + 1))
                                ForEach(frets, id: \.self) { fret in
                                    let position = HuntRound.Position(string: string, fret: fret)
                                    let found = round.found.contains(position)
                                    let wrong = round.lastMistake == position
                                    let marked = promptedPosition == position
                                    Button {
                                        select(position)
                                    } label: {
                                        Text(found ? "\(note) ✓" : marked ? "◆" : wrong ? "×" : "·")
                                            .frame(minWidth: 44, minHeight: 44)
                                            .background(found || marked ? TunerTheme.track : TunerTheme.subtleFill,
                                                        in: RoundedRectangle(cornerRadius: 6))
                                            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(TunerTheme.hairline) }
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(ToolkitStrings.format("String %@, fret %@", (string + 1).formatted(), fret.formatted()))
                                    .accessibilityValue(found ? ToolkitStrings.format("Found %@", note) : marked ? ToolkitStrings.text("Target position") : wrong ? ToolkitStrings.text("Incorrect") : "")
                                    .disabled(mode == .namePosition || outcome != nil)
                                }
                            }
                        }
                    }
                    .padding(8)
                }
                .tunerInset()
                if mode == .namePosition {
                    let notes = pitchClasses.sorted()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))]) {
                        ForEach(notes, id: \.self) { pitchClass in
                            Button(Note(midiNumber: 60 + pitchClass).name.sharpName) {
                                guard canAct else { return }
                                positionGuess = pitchClass
                                if pitchClass != target { nameMistakes += 1 }
                                finish(pitchClass == target ? .correct : .incorrect)
                            }
                            .buttonStyle(ToolkitButtonStyle())
                            .disabled(outcome != nil)
                        }
                    }
                } else if round.assisted {
                    Text(ToolkitStrings.text("Hint used")).foregroundStyle(.secondary)
                }
                if let outcome {
                    let message = switch outcome {
                    case .correct: ToolkitStrings.format("Correct · %@", note)
                    case .incorrect: mode == .namePosition
                        ? ToolkitStrings.format("Incorrect. Answer: %@.", note)
                        : ToolkitStrings.text("Incorrect")
                    case .expired: ToolkitStrings.text("Time’s up")
                    }
                    Text(message).font(.headline)
                }
                HStack {
                    if mode != .namePosition {
                        Button(ToolkitStrings.text("Hint")) {
                            guard canAct else { return }
                            self.round?.hint()
                            if self.round?.complete == true { finish(.correct) }
                        }.disabled(outcome != nil)
                    }
                    Button(ToolkitStrings.text("Skip")) {
                        guard canAct else { return }
                        rememberResult(skipped: true)
                        next()
                    }.disabled(outcome != nil)
                    Button(ToolkitStrings.text("Setup")) { reset() }
                }
            } else {
                Picker(ToolkitStrings.text("Mode"), selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text(ToolkitStrings.text($0.rawValue)).tag($0) }
                }
                Stepper(ToolkitStrings.format("First fret: %@", lowerFret.formatted()), value: $lowerFret, in: 0...upperFret)
                Stepper(ToolkitStrings.format("Last fret: %@", upperFret.formatted()), value: $upperFret, in: lowerFret...24)
                DisclosureGroup(ToolkitStrings.text("Custom filters")) {
                    ForEach(strings.indices, id: \.self) { string in
                        Toggle(ToolkitStrings.format("String %@ · %@", (string + 1).formatted(), strings[string].noteName), isOn: Binding(
                            get: { !excludedStrings.contains(string) },
                            set: { if $0 { excludedStrings.remove(string) } else { excludedStrings.insert(string) } }
                        ))
                    }
                    ForEach(0..<12) { pitch in
                        Toggle(Note(midiNumber: 60 + pitch).name.sharpName, isOn: Binding(
                            get: { pitchClasses.contains(pitch) },
                            set: { if $0 { pitchClasses.insert(pitch) } else { pitchClasses.remove(pitch) } }
                        ))
                    }
                    Picker(ToolkitStrings.text("Octave"), selection: $octave) {
                        Text(ToolkitStrings.text("Any octave")).tag(nil as Int?)
                        ForEach(0...8, id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }
                    Toggle(ToolkitStrings.text("Show string names and fret numbers"), isOn: $showMarkers)
                    Toggle(ToolkitStrings.text("30-second rounds"), isOn: $timed)
                }
                Text(ToolkitStrings.format("Notes in range: %@", positions.count.formatted())).foregroundStyle(.secondary)
                Button(ToolkitStrings.text("Start")) { next() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                    .disabled(positions.isEmpty)
                if positions.isEmpty { Text(ToolkitStrings.text("Choose filters with at least one playable position.")).foregroundStyle(.secondary) }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .toggleStyle(ToolkitToggleStyle())
        .task(id: deadline) {
            guard let deadline else { return }
            let token = roundID
            do { try await ContinuousClock().sleep(until: deadline) } catch { return }
            guard !Task.isCancelled, roundID == token else { return }
            finish(.expired)
        }
        .task(id: outcome != nil && scenePhase != .background ? roundID : nil) {
            guard outcome != nil, scenePhase != .background else { return }
            let token = roundID
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard !Task.isCancelled, roundID == token, outcome != nil,
                  scenePhase != .background else { return }
            next()
        }
        .onChange(of: controller.preset) { _, _ in reset() }
        .onChange(of: controller.capoFret) { _, _ in reset() }
    }

    private func reset() {
        roundID = UUID()
        deadline = nil
        frozenSeconds = nil
        outcome = nil
        target = nil
        round = nil
        bag = []
        promptedPosition = nil
        positionGuess = nil
    }

    private func select(_ position: HuntRound.Position) {
        guard canAct else { return }
        round?.select(position)
        if round?.complete == true { finish(.correct) }
        else if mode == .findOne, round?.lastMistake != nil { finish(.incorrect) }
    }

    private func secondsLeft(until deadline: ContinuousClock.Instant) -> Int64 {
        let remaining = ContinuousClock.now.duration(to: deadline).components
        return max(0, remaining.seconds + (remaining.attoseconds > 0 ? 1 : 0))
    }

    private func finish(_ outcome: Outcome) {
        guard self.outcome == nil else { return }
        self.outcome = outcome
        frozenSeconds = deadline.map { secondsLeft(until: $0) }
        deadline = nil
        rememberResult(skipped: outcome == .expired)
    }

    private func rememberResult(skipped: Bool = false) {
        guard recordsPractice, let round, let target else { return }
        let note = Note(midiNumber: 60 + target).name.sharpName
        let total = mode == .findAll ? round.answers.count : 1
        let found = mode == .namePosition ? (positionGuess == target ? 1 : 0) : round.found.count
        PracticeJournal.shared.record(GameHistoryEntry(
            id: roundID, game: .hunt, configuration: "\(mode.rawValue) · \(note)",
            correct: found, total: total, skipped: skipped ? 1 : 0,
            metrics: ["mistakes": round.mistakes + nameMistakes, "assisted": round.assisted ? 1 : 0]
        ))
    }

    private func next() {
        let positions = positions
        if bag.isEmpty {
            bag = positions.keys.shuffled()
            if bag.count > 1, bag.last == target { bag.swapAt(0, bag.count - 1) }
        }
        guard let note = bag.popLast(), let answers = positions[note] else { return }
        roundID = UUID()
        outcome = nil
        frozenSeconds = nil
        nameMistakes = 0
        deadline = timed ? ContinuousClock().now.advanced(by: .seconds(30)) : nil
        target = note
        round = HuntRound(answers: answers, findAll: mode == .findAll)
        promptedPosition = mode == .namePosition ? answers.randomElement() : nil
        positionGuess = nil
    }
}
