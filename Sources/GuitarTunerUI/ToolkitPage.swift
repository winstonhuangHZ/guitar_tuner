import SwiftUI

struct ToolkitPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(.system(.title2, design: .rounded).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                content
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(20)
            #if os(macOS)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            #else
            .frame(maxWidth: .infinity, alignment: .top)
            #endif
        }
        .background(TunerTheme.background)
    }
}

struct ToolkitSection<Content: View>: View {
    var title: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title).tunerSectionTitle().accessibilityAddTraits(.isHeader)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tunerCard()
    }
}

public struct ToolkitButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var prominent: Bool

    public init(prominent: Bool = false) { self.prominent = prominent }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(prominent ? TunerTheme.onAccent : Color.primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(prominent ? TunerTheme.accent : TunerTheme.subtleFill,
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(TunerTheme.hairline))
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.42)
    }
}
