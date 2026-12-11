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
                        Text(ToolkitStrings.text(["Input", "Tuning", "History", "About"][$0]))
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
            Text(ToolkitStrings.text("Settings"))
                .toolkitPageTitle()
            Spacer()
            Button(ToolkitStrings.text("Done")) { dismiss() }
                .buttonStyle(ToolkitButtonStyle(prominent: true))
                .controlSize(.small)
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ToolkitStrings.text("Input")).tunerSectionTitle()
                Spacer()
                Button(ToolkitStrings.text("Rescan")) { controller.refreshInputDevices() }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
            }

            if controller.availableInputDevices.isEmpty {
                Text(ToolkitStrings.text("No capture devices found. Using the system default."))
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
                    Text(ToolkitStrings.text("System default")).tag("")
                    ForEach(controller.availableInputDevices) { device in
                        Text(device.isDefault ? ToolkitStrings.format("%@ (default)", device.name) : device.name)
                            .tag(device.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            HStack {
                Text(ToolkitStrings.text("Noise rejection"))
                Slider(value: $controller.noiseRejection, in: 2...8, step: 0.5)
                    .accessibilityLabel(ToolkitStrings.text("Noise rejection"))
                Text(controller.noiseRejection, format: .number.precision(.fractionLength(1)))
                    .monospacedDigit()
            }
            Text(ToolkitStrings.text("Increase to ignore more room noise; decrease if quiet notes are missed."))
                .font(.caption).foregroundStyle(.secondary)
            Text(ToolkitStrings.text("Switching device restarts the audio engine, because the hardware format changes with it."))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .tunerCard()
    }

    private var capoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ToolkitStrings.text("Capo")).tunerSectionTitle()
                Spacer()
                Text(controller.capoFret == 0 ? ToolkitStrings.text("none") : ToolkitStrings.format("Fret %@", controller.capoFret.formatted()))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button {
                    controller.capoFret -= 1
                } label: { Image(systemName: "minus") }
                    .accessibilityLabel(ToolkitStrings.text("Lower capo fret"))
                    .disabled(controller.capoFret == 0)
                Button {
                    controller.capoFret += 1
                } label: { Image(systemName: "plus") }
                    .accessibilityLabel(ToolkitStrings.text("Raise capo fret"))
                    .disabled(controller.capoFret >= TuningPreset.maximumCapoFret)
                Spacer()
                Button(ToolkitStrings.text("Clear")) { controller.capoFret = 0 }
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
        return ToolkitStrings.format("Targets move up with the capo: %@. Use the shapes you already know and the tuner follows the sound.", names)
    }

    private var tuningCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(ToolkitStrings.text("Tuning")).tunerSectionTitle()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(ToolkitStrings.text("Reference pitch")).font(.callout)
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
                .accessibilityLabel(ToolkitStrings.text("Reference pitch"))
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(ToolkitStrings.text("In-tune window")).font(.callout)
                    Spacer()
                    Text(ToolkitStrings.format("±%.0f ¢", controller.inTuneToleranceCents))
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
                .accessibilityLabel(ToolkitStrings.text("In-tune window"))
            }
        }
        .tunerCard()
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ToolkitStrings.text("Tuning history")).tunerSectionTitle()
            Toggle(
                "Remember how each string drifts",
                isOn: Binding(
                    get: { controller.isRecordingHistory },
                    set: { controller.setHistoryRecording($0) }
                )
            )

            Text(ToolkitStrings.format("Samples recorded on this device: %@", controller.tuningHistorySummary.sampleCount.formatted()))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button(ToolkitStrings.text("Clear history")) { controller.clearTuningHistory() }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Spacer()
            }
        }
        .tunerCard()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(ToolkitStrings.text("Instrument profiles…")) { showsProfiles = true }
            Toggle(ToolkitStrings.text("Tuning confirmation sound"), isOn: $sounds)
            #if os(iOS)
            Toggle(ToolkitStrings.text("Tuning haptics"), isOn: $haptics)
            Toggle(ToolkitStrings.text("Keep screen awake while tuning"), isOn: $keepsScreenAwake)
            #endif
            Toggle(ToolkitStrings.text("Left-handed diagrams"), isOn: $leftHanded)
            Text(ToolkitStrings.text("Appearance")).tunerSectionTitle()
            ToolkitChoiceGroup(title: "Appearance", selection: $appearance, values: ["system", "light", "dark"]) {
                Text(ToolkitStrings.text($0.capitalized))
            }
            Text(ToolkitStrings.text("About")).tunerSectionTitle()
            Text(ToolkitStrings.text("Audio is analysed on device, never recorded and never uploaded. Settings and tuning history stay in this app's local storage."))
            DisclosureGroup(ToolkitStrings.text("Third-party credits and licenses")) {
                Text(ThirdPartyNotices.text).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if controller.sampleRate > 0 {
                Text(ToolkitStrings.format("Input format: %.1f kHz", controller.sampleRate / 1000))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .tunerCard()
    }
}
