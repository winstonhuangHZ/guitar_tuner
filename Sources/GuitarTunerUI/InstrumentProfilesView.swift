import GuitarTunerKit
import SwiftUI

struct InstrumentProfilesView: View {
    struct Profile: Codable, Identifiable {
        var id = UUID()
        var name = ""
        var tuningID = TuningPreset.standardGuitar.id
        var referencePitch = NoteMath.defaultReferencePitch
        var scaleLengthCM = 64.8
        var strings = ""
    }

    let controller: TunerController
    @Environment(\.dismiss) private var dismiss
    @AppStorage("instrumentProfiles.v1") private var stored = Data()
    @AppStorage("activeInstrumentProfile") private var activeID = ""
    @State private var draft = Profile()

    private var profiles: [Profile] {
        (try? JSONDecoder().decode([Profile].self, from: stored)) ?? []
    }

    var body: some View {
        ToolkitPage(title: "Instrument Profiles") {
            ToolkitSection(title: "Profiles") {
                ForEach(profiles) { profile in
                    Button {
                        draft = profile
                    } label: {
                        Label(profile.name, systemImage: activeID == profile.id.uuidString ? "checkmark" : "guitars")
                    }
                }
                Button("New profile") {
                    draft = Profile(tuningID: controller.preset.id, referencePitch: controller.referencePitch)
                }
            }
            ToolkitSection(title: "Instrument") {
                TextField("Name", text: $draft.name)
                Picker("Tuning", selection: $draft.tuningID) {
                    ForEach(TuningPreset.all + controller.customPresets) { preset in
                        Text(preset.name).tag(preset.id)
                    }
                }
                Stepper("A4 = \(draft.referencePitch, specifier: "%.0f") Hz", value: $draft.referencePitch, in: 400...480)
                TextField("Scale length (cm)", value: $draft.scaleLengthCM, format: .number)
                TextField("String gauges / set", text: $draft.strings)
                if tuning == nil { Text("The saved tuning was removed. Choose a tuning to continue.") }
            }
            ToolkitSection {
                HStack {
                    Button("Save") { save() }.disabled(!isValid)
                    Button("Apply profile") {
                        guard let tuning else { return }
                        save()
                        var selection = controller.selection
                        selection.preset = tuning
                        selection.referencePitch = draft.referencePitch
                        selection.stringSelection = .automatic
                        controller.selection = selection
                        activeID = draft.id.uuidString
                        dismiss()
                    }.disabled(!isValid)
                    Button("Delete profile", role: .destructive) {
                        if activeID == draft.id.uuidString { activeID = "" }
                        store(profiles.filter { $0.id != draft.id })
                        draft = Profile()
                    }.disabled(!profiles.contains { $0.id == draft.id })
                    Button("Done") { dismiss() }
                }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        #if os(macOS)
        .frame(minWidth: 470, minHeight: 420)
        #endif
    }

    private var tuning: TuningPreset? {
        (TuningPreset.all + controller.customPresets).first { $0.id == draft.tuningID }
    }

    private var isValid: Bool {
        tuning != nil && !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (1...300).contains(draft.scaleLengthCM)
    }

    private func save() {
        store(profiles.filter { $0.id != draft.id } + [draft])
    }

    private func store(_ profiles: [Profile]) {
        if let data = try? JSONEncoder().encode(profiles) { stored = data }
    }
}
