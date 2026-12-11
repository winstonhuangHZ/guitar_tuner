import GuitarTunerKit
import SwiftUI

struct ProgressionBuilderView: View {
    let controller: TunerController
    @Environment(\.dismiss) private var dismiss
    @AppStorage("customProgressions.v1") private var stored = Data()
    @State private var draft = CustomProgression()
    @State private var transfer = ""
    @State private var error: String?

    private var saved: [CustomProgression] {
        (try? JSONDecoder().decode([CustomProgression].self, from: stored)) ?? []
    }

    var body: some View {
        ToolkitPage(title: "Progression Builder") {
            ToolkitSection(title: "Saved progressions") {
                ForEach(saved) { item in
                    Button(item.name) { draft = item; error = nil }
                }
                Button("New progression") { draft = CustomProgression(); error = nil }
            }
            ToolkitSection(title: "Settings") {
                TextField("Name", text: $draft.name)
                Stepper("Tempo \(Int(draft.tempo)) BPM", value: $draft.tempo, in: 30...260, step: 1)
                Picker("Time signature", selection: $draft.meterID) {
                    ForEach(MetronomePattern.all) { Text($0.displayName).tag($0.id) }
                }
                Picker("Shape key", selection: $draft.key) {
                    ForEach(ProgressionKey.all) { Text($0.displayName).tag($0) }
                }
                Toggle("Roman-number roots (relative to key)", isOn: $draft.roman)
                Stepper("Capo fret \(draft.capo)", value: $draft.capo, in: 0...12)
                Toggle("Loop practice", isOn: $draft.loops)
                Stepper("Count-in bars \(draft.countIn)", value: $draft.countIn, in: 0...2)
            }
            ToolkitSection(title: "Chords") {
                ForEach(draft.chords.indices, id: \.self) { index in
                    chordEditor(index)
                }
                Button("Add chord") { draft.chords.append(.init()) }.disabled(draft.chords.count >= 24)
            }
            ToolkitSection {
                DisclosureGroup("Import, export and share") {
                    TextEditor(text: $transfer).frame(minHeight: 70).accessibilityLabel("Progression JSON")
                    HStack {
                        Button("Show JSON") { export() }
                        Button("Import JSON") { loadImport() }
                        ShareLink(item: textDescription) { Text("Share chord text") }
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.secondary) }
            ToolkitSection {
                HStack {
                    Button("Save") { save() }
                    Button("Use for practice") { apply() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                    Button("Delete saved", role: .destructive) {
                        persist(saved.filter { $0.id != draft.id })
                        draft = CustomProgression()
                    }.disabled(!saved.contains { $0.id == draft.id })
                    Button("Close") { dismiss() }
                }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .toggleStyle(ToolkitToggleStyle())
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 620)
        #endif
    }

    private func chordEditor(_ index: Int) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Picker(draft.roman ? "Degree" : "Root", selection: $draft.chords[index].root) {
                    ForEach(NoteName.allCases, id: \.self) { note in
                        Text(draft.roman ? CustomProgression.degrees[note.rawValue] : note.sharpName).tag(note)
                    }
                }
                Picker("Quality", selection: $draft.chords[index].quality) {
                    ForEach(ChordQuality.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            }
            Stepper("\(draft.chords[index].beats) beats", value: $draft.chords[index].beats, in: 1...16)
            HStack {
                Button("Up") { draft.chords.swapAt(index, index - 1) }.disabled(index == 0)
                Button("Down") { draft.chords.swapAt(index, index + 1) }.disabled(index + 1 == draft.chords.count)
                Button("Remove", role: .destructive) { draft.chords.remove(at: index) }.disabled(draft.chords.count <= 1)
            }.buttonStyle(ToolkitButtonStyle())
        }
    }

    private var textDescription: String {
        draft.name + "\n" + draft.chords.map { chord in
            let root = draft.roman ? InstrumentCalculations.transpose(draft.key.tonic, by: chord.root.rawValue) : chord.root
            return "\(root.sharpName)\(chord.quality.symbol) (\(chord.beats))"
        }.joined(separator: " – ")
    }

    private func loadImport() {
        do {
            let imported = try JSONDecoder().decode(CustomProgression.self, from: Data(transfer.utf8))
            guard imported.isValid else { throw CustomProgression.ResolutionError.invalid }
            draft = imported
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func export() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(draft) { transfer = String(decoding: data, as: UTF8.self) }
    }

    private func persist(_ items: [CustomProgression]) {
        if let data = try? JSONEncoder().encode(items) { stored = data }
    }

    private func save() {
        guard draft.isValid else { error = CustomProgression.ResolutionError.invalid.localizedDescription; return }
        persist(saved.filter { $0.id != draft.id } + [draft])
        error = nil
    }

    private func apply() {
        do {
            let progression = try draft.resolve(tuning: controller.preset)
            controller.useCustomProgression(draft, resolved: progression)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
