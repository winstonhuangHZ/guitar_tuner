import GuitarTunerKit
import SwiftUI

struct FretboardHuntView: View {
    let controller: TunerController
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    @State private var findAll = true
    @State private var upperFret = 5
    @State private var chromatic = false
    @AppStorage("fretboardHunt.lastResult") private var lastResult = ""
    @State private var target: Int?
    @State private var round: HuntRound?
    @State private var bag: [Int] = []

    private var strings: [InstrumentString] {
        Array(controller.preset.strings(capoFret: controller.capoFret).reversed())
    }

    var body: some View {
        ToolkitPage(title: "Fretboard Hunt") {
            Text("\(controller.preset.name) · Capo \(controller.capoFret) · Frets 0–\(upperFret)")
                .foregroundStyle(.secondary)
            if let round, let target {
                let note = Note(midiNumber: 60 + target).name.sharpName
                Text(findAll ? "Find every \(note)" : "Find a \(note)").font(.title)
                Text("\(round.found.count) / \(findAll ? round.answers.count : 1) found · \(round.mistakes) mistakes")
                ScrollView(.horizontal) {
                    Grid(alignment: .leading, horizontalSpacing: 4, verticalSpacing: 4) {
                        let frets = leftHanded ? Array((0...upperFret).reversed()) : Array(0...upperFret)
                        GridRow {
                            Text("String")
                            ForEach(frets, id: \.self) { Text("\($0)").frame(minWidth: 44) }
                        }
                        ForEach(strings.indices, id: \.self) { string in
                            GridRow {
                                Text(strings[string].noteName)
                                ForEach(frets, id: \.self) { fret in
                                    let position = HuntRound.Position(string: string, fret: fret)
                                    let found = round.found.contains(position)
                                    let wrong = round.lastMistake == position
                                    Button {
                                        select(position)
                                    } label: {
                                        Text(found ? "\(note) ✓" : wrong ? "×" : "·")
                                            .frame(minWidth: 44, minHeight: 44)
                                            .background(found ? TunerTheme.track : TunerTheme.subtleFill)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("String \(string + 1), fret \(fret)")
                                    .accessibilityValue(found ? "Found \(note)" : wrong ? "Incorrect" : "")
                                }
                            }
                        }
                    }
                }
                if round.assisted { Text("Hint used").foregroundStyle(.secondary) }
                Button(round.complete ? "Complete! Next note" : "Find the remaining notes") { next() }
                    .buttonStyle(ToolkitButtonStyle(prominent: true)).disabled(!round.complete)
                HStack {
                    Button("Hint") { self.round?.hint(); rememberResult() }.disabled(round.complete)
                    Button("Skip") { next() }
                    Button("Setup") { reset() }
                }
            } else {
                Picker("Mode", selection: $findAll) {
                    Text("Find All").tag(true)
                    Text("Find a Note").tag(false)
                }
                Picker("Frets", selection: $upperFret) {
                    Text("0–5").tag(5)
                    Text("0–12").tag(12)
                }
                Toggle("Include accidentals", isOn: $chromatic)
                if !lastResult.isEmpty { Text(lastResult).foregroundStyle(.secondary) }
                Button("Start") { next() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                    .disabled(strings.isEmpty)
                if strings.isEmpty { Text("Choose a tuning with strings to start.").foregroundStyle(.secondary) }
            }
        }
        .onChange(of: controller.preset) { _, _ in reset() }
        .onChange(of: controller.capoFret) { _, _ in reset() }
    }

    private func reset() {
        target = nil
        round = nil
        bag = []
    }

    private func select(_ position: HuntRound.Position) {
        round?.select(position)
        rememberResult()
    }

    private func rememberResult() {
        guard let round, round.complete, let target else { return }
        let note = Note(midiNumber: 60 + target).name.sharpName
        lastResult = "Last note · \(note) · \(round.mistakes) mistakes" + (round.assisted ? " · assisted" : "")
    }

    private func next() {
        let positions = HuntRound.positions(openNotes: strings.map(\.midiNumber), frets: 0...upperFret)
        if bag.isEmpty {
            bag = positions.keys.filter { chromatic || [0, 2, 4, 5, 7, 9, 11].contains($0) }.shuffled()
            if bag.count > 1, bag.last == target { bag.swapAt(0, bag.count - 1) }
        }
        guard let note = bag.popLast(), let answers = positions[note] else { return }
        target = note
        round = HuntRound(answers: answers, findAll: findAll)
    }
}
