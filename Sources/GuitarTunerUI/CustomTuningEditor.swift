import GuitarTunerKit
import SwiftUI

struct CustomTuningEditor: View {
    @Environment(\.dismiss) private var dismiss
    let controller: TunerController
    let preset: TuningPreset?
    @State private var name: String
    @State private var notes: [Int]

    init(controller: TunerController, preset: TuningPreset?) {
        self.controller = controller
        self.preset = preset
        _name = State(initialValue: preset?.name ?? "")
        _notes = State(initialValue: preset?.strings.map(\.midiNumber) ?? [40, 45, 50, 55, 59, 64])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(preset == nil ? "New tuning" : "Edit tuning").font(.title2.bold())
            TextField("Tuning name", text: $name)
            Text("Choose each open-string note, from the thickest string to the thinnest.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(notes.indices, id: \.self) { index in
                HStack {
                    Text("String \(notes.count - index)")
                    Spacer()
                    Picker("String \(notes.count - index)", selection: $notes[index]) {
                        ForEach(23...88, id: \.self) { midi in
                            Text(Note(midiNumber: midi).description()).tag(midi)
                        }
                    }.labelsHidden().frame(width: 100)
                    Button(role: .destructive) { notes.remove(at: index) } label: {
                        Image(systemName: "minus.circle")
                    }.disabled(notes.count <= 1)
                }
            }
            Button("Add string") { notes.append(notes.last ?? 64) }.disabled(notes.count >= 8)
            Text("Large pitch changes may require different string gauges. Raise tension slowly.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    controller.saveCustomPreset(id: preset?.id, name: name, midiNumbers: notes)
                    dismiss()
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(minWidth: 340)
    }
}
