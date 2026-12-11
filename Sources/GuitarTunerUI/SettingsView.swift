import GuitarTunerKit
import SwiftUI

/// Settings: input device, capo, reference pitch, tolerance and the tuning history.
public struct SettingsView: View {
    @Bindable public var controller: TunerController
    @Environment(\.dismiss) private var dismiss
    @State private var settingsSection = 0
    @State private var showsProfiles = false
    @AppStorage("toolkitTunerHaptics") private var haptics = true
    @AppStorage("toolkitTunerSounds") private var sounds = false
    @AppStorage("toolkitKeepScreenAwake") private var keepsScreenAwake = false
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    @AppStorage("toolkitAppearance") private var appearance = "system"

    public init(controller: TunerController) {
        self.controller = controller
    }

    public var body: some View {
        ZStack {
            TunerTheme.background
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    ToolkitChoiceGroup(title: "Settings section", selection: $settingsSection, values: [0, 1, 2, 3]) {
                        Text(["Input", "Tuning", "History", "About"][$0])
                    }
                    switch settingsSection {
                    case 0: inputCard
                    case 1:
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 16) {
                                capoCard.frame(minWidth: 260, maxWidth: .infinity)
                                tuningCard.frame(minWidth: 260, maxWidth: .infinity)
                            }
                            VStack(spacing: 16) { capoCard; tuningCard }
                        }
                    case 2: historyCard
                    default: aboutCard
                    }
                }
                .frame(maxWidth: 700, alignment: .leading)
                .padding(TunerTheme.pageInset)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .toggleStyle(ToolkitToggleStyle())
        .sheet(isPresented: $showsProfiles) { InstrumentProfilesView(controller: controller) }
        #if os(macOS)
        .frame(minWidth: 570, minHeight: 470)
        #endif
    }

    private var header: some View {
        HStack {
            Text("Settings")
                .toolkitPageTitle()
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(ToolkitButtonStyle(prominent: true))
                .controlSize(.small)
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Input").tunerSectionTitle()
                Spacer()
                Button("Rescan") { controller.refreshInputDevices() }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
            }

            if controller.availableInputDevices.isEmpty {
                Text("No capture devices found. Using the system default.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Picker(
                    "Input device",
                    selection: Binding(
                        get: { controller.selectedInputDeviceID ?? "" },
                        set: { controller.selectInputDevice(id: $0.isEmpty ? nil : $0) }
                    )
                ) {
                    Text("System default").tag("")
                    ForEach(controller.availableInputDevices) { device in
                        Text(device.isDefault ? "\(device.name) (default)" : device.name)
                            .tag(device.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            HStack {
                Text("Noise rejection")
                Slider(value: $controller.noiseRejection, in: 2...8, step: 0.5)
                    .accessibilityLabel("Noise rejection")
                Text(controller.noiseRejection, format: .number.precision(.fractionLength(1)))
                    .monospacedDigit()
            }
            Text("Increase to ignore more room noise; decrease if quiet notes are missed.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Switching device restarts the audio engine, because the hardware format changes with it.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .tunerCard()
    }

    private var capoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Capo").tunerSectionTitle()
                Spacer()
                Text(controller.capoFret == 0 ? "none" : "fret \(controller.capoFret)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button {
                    controller.capoFret -= 1
                } label: { Image(systemName: "minus") }
                    .accessibilityLabel("Lower capo fret")
                    .disabled(controller.capoFret == 0)
                Button {
                    controller.capoFret += 1
                } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Raise capo fret")
                    .disabled(controller.capoFret >= TuningPreset.maximumCapoFret)
                Spacer()
                Button("Clear") { controller.capoFret = 0 }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
            }
            .buttonStyle(ToolkitButtonStyle())
            if controller.capoFret > 0 {
                Text(capoExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tunerCard()
    }

    private var capoExplanation: String {
        let strings = controller.preset.strings(capoFret: controller.capoFret)
        let names = strings.map(\.noteName).joined(separator: " ")
        return "Targets move up with the capo: \(names). Use the shapes you already know and the tuner follows the sound."
    }

    private var tuningCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tuning").tunerSectionTitle()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Reference pitch").font(.callout)
                    Spacer()
                    Text(TunerFormat.referencePitch(controller.referencePitch))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { controller.referencePitch },
                        set: { controller.referencePitch = $0 }
                    ),
                    in: 415...466,
                    step: 1
                )
                .tint(TunerTheme.accent)
                .accessibilityLabel("Reference pitch")
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("In-tune window").font(.callout)
                    Spacer()
                    Text(String(format: "±%.0f ¢", controller.inTuneToleranceCents))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { controller.inTuneToleranceCents },
                        set: { controller.inTuneToleranceCents = $0 }
                    ),
                    in: 1...15,
                    step: 1
                )
                .tint(TunerTheme.inTune)
                .accessibilityLabel("In-tune window")
            }
        }
        .tunerCard()
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tuning history").tunerSectionTitle()
            Toggle(
                "Remember how each string drifts",
                isOn: Binding(
                    get: { controller.isRecordingHistory },
                    set: { controller.setHistoryRecording($0) }
                )
            )

            Text("\(controller.tuningHistorySummary.sampleCount) samples recorded on this device.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Clear history") { controller.clearTuningHistory() }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Spacer()
            }
        }
        .tunerCard()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button("Instrument profiles…") { showsProfiles = true }
            Toggle("Tuning confirmation sound", isOn: $sounds)
            #if os(iOS)
            Toggle("Tuning haptics", isOn: $haptics)
            Toggle("Keep screen awake while tuning", isOn: $keepsScreenAwake)
            #endif
            Toggle("Left-handed diagrams", isOn: $leftHanded)
            Text("Appearance").tunerSectionTitle()
            ToolkitChoiceGroup(title: "Appearance", selection: $appearance, values: ["system", "light", "dark"]) {
                Text($0.capitalized)
            }
            Text("About").tunerSectionTitle()
            Text("Audio is analysed on device, never recorded and never uploaded. Settings and tuning history stay in this app's local storage.")
            DisclosureGroup("Third-party credits and licenses") {
                Text(ThirdPartyNotices.text).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if controller.sampleRate > 0 {
                Text(String(format: "Input format: %.1f kHz", controller.sampleRate / 1000))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .tunerCard()
    }
}
