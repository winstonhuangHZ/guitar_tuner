import Foundation

/// Exact pitch-class matches; no omitted tones or inferred roots are assumed.
public enum ReverseChordFinder {
    public struct Match: Identifiable, Sendable {
        public let root: NoteName
        public let quality: ChordQuality
        public let bass: NoteName
        public var id: String { "\(root.rawValue)-\(quality.rawValue)" }
        public var name: String {
            let chord = root.sharpName + quality.symbol
            return bass == root ? chord : chord + "/" + bass.sharpName
        }
    }

    public static func find(notes: [Note]) -> [Match] {
        guard let bass = notes.min(by: { $0.midiNumber < $1.midiNumber })?.name else { return [] }
        let pitches = Set(notes.map { $0.name.rawValue })
        guard pitches.count >= 2 else { return [] }
        return NoteName.allCases.flatMap { root in
            ChordQuality.allCases.compactMap { quality -> Match? in
                guard quality.pitchClasses(abovePitchClass: root.rawValue) == pitches else { return nil }
                return Match(root: root, quality: quality, bass: bass)
            }
        }.sorted {
            if ($0.root == bass) != ($1.root == bass) { return $0.root == bass }
            return $0.id < $1.id
        }
    }
}
