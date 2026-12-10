import GuitarTunerKit
import SwiftUI

/// A neutral, high-contrast palette for the toolkit.
/// The app currently uses a light appearance across its shared interfaces.
public enum TunerTheme {
    // MARK: Accents

    /// Too low.
    public static let flat = Color(white: 0.32)
    /// Too high.
    public static let sharp = Color(white: 0.42)
    /// In tune.
    public static let inTune = Color(white: 0.22)
    /// No signal.
    public static let idle = Color(white: 0.62)
    public static let accent = Color(white: 0.18)

    // MARK: Surfaces

    /// Page background: white with the faintest grey so white cards still read as cards.
    public static let canvas = Color(white: 0.975)
    public static let surface = Color.white
    /// Unfilled meter / gauge track.
    public static let track = Color.black.opacity(0.07)
    /// Card and control outlines.
    public static let hairline = Color.black.opacity(0.08)
    /// Inset areas (spectrum, history, chips).
    public static let subtleFill = Color.black.opacity(0.035)
    /// Text on top of `accent`.
    public static let onAccent = Color.white
    /// Text and marks drawn directly on the page.
    public static let onCanvas = Color.black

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
        return String(format: "%.2f Hz", hertz)
    }

    public static func cents(_ cents: Double?) -> String {
        guard let cents, cents.isFinite else { return "—" }
        return String(format: "%+.1f ¢", cents)
    }

    public static func decibels(rms: Double) -> String {
        let value = SignalMetrics.decibels(fromRMS: rms)
        guard value.isFinite else { return "−∞ dBFS" }
        return String(format: "%.0f dBFS", value)
    }

    public static func referencePitch(_ hertz: Double) -> String {
        String(format: "A4 = %.0f Hz", hertz)
    }
}

public extension View {
    func tunerCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(TunerTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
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
