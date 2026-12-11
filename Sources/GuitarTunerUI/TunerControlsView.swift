import GuitarTunerKit
import SwiftUI

/// Settings card: input mode, tuning preset, reference pitch and in-tune window.
public struct TunerControlsView: View {
    @Bindable public var controller: TunerController
    @State private var showsTuningLibrary = false

    public init(controller: TunerController) {
        self.controller = controller
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            inputSection
            presetSection
            referencePitchSection
            toleranceSection
            filterReadout
        }
    }

    // MARK: - Input mode

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ToolkitStrings.text("Input")).tunerSectionTitle()
            ToolkitChoiceGroup(title: "Input mode", selection: $controller.inputMode, values: AudioInputMode.allCases) { Label(ToolkitStrings.text($0.displayName), systemImage: $0.symbolName) }

            Text(ToolkitStrings.text(controller.inputMode.summary))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Preset

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ToolkitStrings.text("Tuning")).tunerSectionTitle()
            Button { showsTuningLibrary = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "tuningfork").foregroundStyle(TunerTheme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ToolkitStrings.text("Browse tunings")).font(.subheadline.weight(.semibold))
                        Text(controller.preset.name).font(.callout)
                        Text(presetDetail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
            }.buttonStyle(ToolkitButtonStyle())
        }
        .sheet(isPresented: $showsTuningLibrary) {
            TuningLibraryView(controller: controller)
        }
    }

    private var presetDetail: String {
        let preset = controller.preset
        if preset.isChromatic { return ToolkitStrings.text("Tracks the nearest semitone") }
        let names = preset.strings.map(\.noteName).joined(separator: " · ")
        return "\(ToolkitStrings.text(preset.instrument)) — \(names)"
    }

    // MARK: - Reference pitch

    private var referencePitchSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(ToolkitStrings.text("Reference pitch")).tunerSectionTitle()
                Spacer()
                Text(TunerFormat.referencePitch(controller.referencePitch))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if controller.referencePitch != NoteMath.defaultReferencePitch {
                    Button("440") { controller.referencePitch = NoteMath.defaultReferencePitch }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(TunerTheme.accent)
                }
            }
            Slider(value: $controller.referencePitch, in: 415...466, step: 1)
                .tint(TunerTheme.accent)
        }
    }

    // MARK: - Tolerance

    private var toleranceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(ToolkitStrings.text("In-tune window")).tunerSectionTitle()
                Spacer()
                Text(ToolkitStrings.format("±%.0f ¢", controller.inTuneToleranceCents))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $controller.inTuneToleranceCents, in: 1...15, step: 1)
                .tint(TunerTheme.inTune)
        }
    }

    // MARK: - Filter readout

    private var filterReadout: some View {
        let profile = controller.activeProfile
        let highPass = profile.highPassFrequency.map { ToolkitStrings.format("%.0f Hz", $0) } ?? ToolkitStrings.text("off")
        let lowPass = profile.lowPassFrequency.map { ToolkitStrings.format("%.0f Hz", $0) } ?? ToolkitStrings.text("off")
        return VStack(alignment: .leading, spacing: 4) {
            Divider().opacity(0.3)
            Text(ToolkitStrings.format("Filters: high-pass %@, low-pass %@ · detection range %@–%@ Hz",
                                       highPass, lowPass, Int(profile.minFrequency).formatted(),
                                       Int(profile.maxFrequency).formatted()))
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
