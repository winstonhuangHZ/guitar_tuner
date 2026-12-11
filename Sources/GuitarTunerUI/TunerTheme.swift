import GuitarTunerKit
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A neutral, high-contrast palette for the toolkit.

public enum TunerTheme {
    private static func adaptive(light: Double, dark: Double) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(white: isDark ? dark : light, alpha: 1)
        })
        #else
        Color(uiColor: UIColor { traits in
            UIColor(white: traits.userInterfaceStyle == .dark ? dark : light, alpha: 1)
        })
        #endif
    }

    public static func preferredScheme(_ preference: String) -> ColorScheme? {
        switch preference {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    // MARK: Accents

    /// Too low.
    public static let flat = adaptive(light: 0.32, dark: 0.72)
    /// Too high.
    public static let sharp = adaptive(light: 0.42, dark: 0.80)
    /// In tune.
    public static let inTune = adaptive(light: 0.22, dark: 0.88)
    /// No signal.
    public static let idle = adaptive(light: 0.62, dark: 0.56)
    public static let accent = adaptive(light: 0.18, dark: 0.85)

    public static let cardRadius: CGFloat = 14
    public static let controlRadius: CGFloat = 9
    public static let pageInset: CGFloat = 20
    public static var controlHeight: CGFloat {
        #if os(macOS)
        34
        #else
        44
        #endif
    }

    // MARK: Surfaces

    /// Page background: white with the faintest grey so white cards still read as cards.
    public static let canvas = adaptive(light: 0.965, dark: 0.075)
    public static let surface = adaptive(light: 0.995, dark: 0.125)
    /// Unfilled meter / gauge track.
    public static let track = Color.primary.opacity(0.07)
    /// Card and control outlines.
    public static let hairline = Color.primary.opacity(0.12)
    /// Inset areas (spectrum, history, chips).
    public static let subtleFill = Color.primary.opacity(0.035)
    /// Text on top of `accent`.
    public static let onAccent = adaptive(light: 1, dark: 0.08)
    /// Text and marks drawn directly on the page.
    public static let onCanvas = Color.primary

    public static func color(for direction: TunerReading.Direction) -> Color {
        switch direction {
        case .flat: flat
        case .sharp: sharp
        case .inTune: inTune
        case .idle: idle
        }
    }

    @ViewBuilder
    public static var background: some View {
        canvas.ignoresSafeArea()
    }
}

public enum TunerFormat {
    public static func frequency(_ hertz: Double?) -> String {
        guard let hertz, hertz.isFinite, hertz > 0 else { return "—" }
        return ToolkitStrings.format("%.2f Hz", hertz)
    }

    public static func cents(_ cents: Double?) -> String {
        guard let cents, cents.isFinite else { return "—" }
        return ToolkitStrings.format("%+.1f ¢", cents)
    }

    public static func decibels(rms: Double) -> String {
        let value = SignalMetrics.decibels(fromRMS: rms)
        guard value.isFinite else { return "−∞ dBFS" }
        return ToolkitStrings.format("%.0f dBFS", value)
    }

    public static func referencePitch(_ hertz: Double) -> String {
        ToolkitStrings.format("A4 = %.0f Hz", hertz)
    }
}

public extension View {
    func toolkitPageTitle() -> some View {
        font(.title2.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }

    func tunerCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: TunerTheme.cardRadius, style: .continuous)
                    .fill(TunerTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: TunerTheme.cardRadius, style: .continuous)
                    .strokeBorder(TunerTheme.hairline, lineWidth: 1)
            )

    }

    func tunerSectionTitle() -> some View {
        self
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .kerning(0.6)
    }

    /// Inset panel used inside a card (spectrum, history, chips).
    func tunerInset(cornerRadius: CGFloat = 12) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(TunerTheme.subtleFill)
        )
    }
}
