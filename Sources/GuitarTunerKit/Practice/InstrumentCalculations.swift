import Foundation

public enum InstrumentCalculations {
    public static func intonationCents(open: Double, fretted: Double) -> Double? {
        guard open.isFinite, fretted.isFinite, open > 0, fretted > 0 else { return nil }
        return 1200 * (log2(fretted) - log2(open) - 1)
    }

    public static func tensionRatio(semitones: Double) -> Double {
        pow(2, semitones / 6)
    }

    public static func tensionNewtons(massPerMeter: Double, scaleMeters: Double, hertz: Double) -> Double? {
        guard [massPerMeter, scaleMeters, hertz].allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        let result = massPerMeter * pow(2 * scaleMeters * hertz, 2)
        return result.isFinite ? result : nil
    }

    public static func transpose(_ note: NoteName, by semitones: Int) -> NoteName {
        NoteName(rawValue: (note.rawValue + semitones % 12 + 12) % 12) ?? note
    }
}

/// One row per conventional key. Enharmonic spellings use the written key signature.
public struct FifthsKey: Identifiable, Sendable {
    public let signature: Int
    public let major: String
    public let minor: String
    public var id: Int { signature }

    public static let all = zip(
        -7...7,
        zip(["C♭", "G♭", "D♭", "A♭", "E♭", "B♭", "F", "C", "G", "D", "A", "E", "B", "F♯", "C♯"],
            ["A♭", "E♭", "B♭", "F", "C", "G", "D", "A", "E", "B", "F♯", "C♯", "G♯", "D♯", "A♯"])
    ).map { FifthsKey(signature: $0.0, major: $0.1.0, minor: $0.1.1) }

    public var scale: [String] {
        let letters = Array("CDEFGAB")
        let tonic = letters.firstIndex(of: major.first ?? "C") ?? 0
        let order = Array(signature < 0 ? "BEADGCF" : "FCGDAEB")
        let altered = order.prefix(abs(signature))
        return (0..<7).map { index in
            let letter = letters[(tonic + index) % 7]
            return String(letter) + (altered.contains(letter) ? (signature < 0 ? "♭" : "♯") : "")
        }
    }

    public func chords(minor isMinor: Bool) -> [String] {
        let notes = scale
        let pitches = isMinor ? Array(notes.suffix(2)) + Array(notes.prefix(5)) : notes
        let suffixes = isMinor ? ["m", "dim", "", "m", "m", "", ""] : ["", "m", "m", "", "", "m", "dim"]
        return zip(pitches, suffixes).map(+)
    }
}
