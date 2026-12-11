import SwiftUI

struct ToolkitPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title, bundle: ToolkitStrings.bundle).toolkitPageTitle()
                    .padding(.bottom, 4)
                content
            }
            .frame(maxWidth: 700, alignment: .leading)
            .padding(TunerTheme.pageInset)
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
                Text(title, bundle: ToolkitStrings.bundle).tunerSectionTitle().accessibilityAddTraits(.isHeader)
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
        ToolkitButtonSurface(prominent: prominent, pressed: configuration.isPressed) {
            configuration.label
        }
        .opacity(enabled ? 1 : 0.45)
    }
}

private struct ToolkitButtonSurface<Content: View>: View {
    let prominent: Bool
    let pressed: Bool
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: TunerTheme.controlRadius, style: .continuous)
        content
            .font(.callout.weight(.medium))
            .foregroundStyle(prominent ? TunerTheme.onAccent : Color.primary)
            .padding(.horizontal, 12)
            .frame(minHeight: TunerTheme.controlHeight)
            .background(prominent ? TunerTheme.accent : hovering && enabled ? TunerTheme.track : TunerTheme.subtleFill, in: shape)
            .overlay(shape.strokeBorder(TunerTheme.hairline))
            .contentShape(shape)
            .opacity(pressed ? 0.74 : 1)
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovering)
    }
}

struct ToolkitChoiceGroup<Value: Hashable, Choice: View>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let values: [Value]
    @ViewBuilder var label: (Value) -> Choice

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) { choices }
                .fixedSize(horizontal: true, vertical: false)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 5)], spacing: 5) { choices }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title, bundle: ToolkitStrings.bundle))
    }

    private var choices: some View {
        ForEach(values, id: \.self) { value in
            Button { selection = value } label: {
                HStack(spacing: 5) {
                    if selection == value { Image(systemName: "checkmark").accessibilityHidden(true) }
                    label(value)
                }
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(ToolkitButtonStyle(prominent: value == selection))
            .accessibilityAddTraits(value == selection ? .isSelected : [])
        }
    }
}

public struct ToolkitToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 17, weight: .medium))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(ToolkitButtonStyle())
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

struct ToolkitMetric: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title, bundle: ToolkitStrings.bundle).tunerSectionTitle()
            Text(value).font(.title2.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
