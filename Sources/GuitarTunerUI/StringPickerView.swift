import GuitarTunerKit
import SwiftUI

/// Target selector: "Auto" plus one chip per string of the current preset.
///
/// Locking a string is the reliable way to tune: the needle then only compares against
/// that one string instead of hopping to a neighbour when the pitch drifts.
public struct StringPickerView: View {
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public var preset: TuningPreset
    public var selection: StringSelection
    public var referencePitch: Double
    /// String currently detected by the tuner, highlighted subtly.
    public var detectedStringID: Int?
    public var onSelect: (StringSelection) -> Void

    public init(
        preset: TuningPreset,
        selection: StringSelection,
        referencePitch: Double,
        detectedStringID: Int?,
        onSelect: @escaping (StringSelection) -> Void
    ) {
        self.preset = preset
        self.selection = selection
        self.referencePitch = referencePitch
        self.detectedStringID = detectedStringID
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ToolkitStrings.text("Target")).tunerSectionTitle()
                Spacer()
                Text(preset.isChromatic ? ToolkitStrings.text("chromatic — nearest semitone") : preset.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            #if os(macOS)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], alignment: .leading, spacing: 8) {
                chips
            }
            #else
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chips
                }
                .padding(.vertical, 2)
            }
            #endif
        }
    }

    @ViewBuilder
    private var chips: some View {
        chip(title: ToolkitStrings.text("Auto"), subtitle: ToolkitStrings.text(preset.isChromatic ? "note" : "any string"), isSelected: selection == .automatic, isDetected: false, action: { onSelect(.automatic) })
        ForEach(leftHanded ? Array(preset.strings.reversed()) : preset.strings) { string in
            chip(title: string.noteName, subtitle: string.frequency(referencePitch: referencePitch).formatted(.number.precision(.fractionLength(1))), isSelected: selection == .locked(string.id), isDetected: detectedStringID == string.id, action: { onSelect(.locked(string.id)) })
        }
    }

    private func chip(
        title: String,
        subtitle: String,
        isSelected: Bool,
        isDetected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title)
                    .font(.system(.headline, design: .rounded))
                Text(subtitle)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(isSelected ? TunerTheme.onAccent.opacity(0.85) : .secondary)
            }
            .frame(minWidth: 58)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        isSelected
                            ? TunerTheme.accent
                            : (isDetected ? TunerTheme.inTune.opacity(0.12) : TunerTheme.subtleFill)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isDetected ? TunerTheme.inTune.opacity(0.85) : TunerTheme.hairline,
                        lineWidth: isDetected ? 2 : 1
                    )
            )
            .foregroundStyle(isSelected ? TunerTheme.onAccent : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isSelected)
    }
}
