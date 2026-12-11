import Foundation

public enum TuningSearch {
    /// Compares names, category labels and note sequences without punctuation or octave
    /// numbers in the pitch-class aliases. Both sharp and flat spellings are indexed.
    public static func matches(_ preset: TuningPreset, query: String, labels: [String] = []) -> Bool {
        let needle = normalize(query)
        guard !needle.isEmpty else { return true }
        let names = preset.strings.map { $0.note.name }
        let sequences = [
            names.map(\.sharpName).joined(),
            names.map(\.flatName).joined(),
            preset.strings.map(\.noteName).joined()
        ]
        let aliases: [String]
        switch preset.id {
        case TuningPreset.standardGuitar.id: aliases = ["standard tuning", "eadgbe"]
        case TuningPreset.openGFiveString.id: aliases = ["keef tuning", "five string open g"]
        case TuningPreset.ukulele.id: aliases = ["high g", "high-g", "gcea"]
        case TuningPreset.ukuleleLowG.id: aliases = ["low g", "low-g", "gcea"]
        case TuningPreset.newStandard.id: aliases = ["NST", "guitar craft tuning"]
        default: aliases = []
        }
        return ([preset.name, preset.instrument, preset.id] + sequences + labels + aliases)
            .contains { normalize($0).contains(needle) }
    }

    private static func normalize(_ value: String) -> String {
        let folded = value.lowercased()
            .replacingOccurrences(of: "♯", with: "#")
            .replacingOccurrences(of: "♭", with: "b")
            .folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return String(folded.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == "#"
        })
    }
}
