import Foundation

/// A proposed hand assignment. A model result is a heuristic, not a physical guarantee.
public struct ChordFingering: Sendable, Equatable {
    public enum Source: Sendable, Equatable { case community, estimated }
    public struct Barre: Sendable, Equatable {
        public var finger: Int
        public var fret: Int
        public var firstString: Int
        public var lastString: Int
    }
    public var fingers: [Int?]
    public var barres: [Barre]
    public var source: Source
}

/// Conservative backtracking model, informed by the Dadabe hand-model approach.
/// Unlike a greedy grouping, a barre cannot cross an open or lower-fretted string.
public enum ChordFingeringSolver {
    public static func solve(_ frets: [Int?]) -> ChordFingering? {
        guard !frets.isEmpty, frets.contains(where: { $0 != nil }) else { return nil }
        let pressed = frets.indices.filter { (frets[$0] ?? 0) > 0 }
        guard pressed.count <= 8 else { return nil }
        if pressed.isEmpty { return ChordFingering(fingers: Array(repeating: nil, count: frets.count), barres: [], source: .estimated) }
        let positive = pressed.compactMap { frets[$0] }
        guard positive.max()! - positive.min()! <= 3 else { return nil }

        // Try independent fingers first, then one index-finger barre. Do not infer
        // a barre across muted strings: muting technique cannot be determined here.
        var groups: [[Int]] = []
        if pressed.count <= 4 { groups.append([]) }
        for fret in Set(positive).sorted() {
            let sameFret = pressed.filter { frets[$0] == fret }
            guard sameFret.count >= 2, let first = sameFret.first, let last = sameFret.last else { continue }
            guard (first...last).allSatisfy({ (frets[$0] ?? -1) >= fret }) else { continue }
            groups.append(sameFret)
        }

        for barreStrings in groups {
            var units: [(fret: Int, strings: [Int])] = []
            if let first = barreStrings.first, let fret = frets[first] {
                units.append((fret, barreStrings))
            }
            for index in pressed where !barreStrings.contains(index) {
                units.append((frets[index]!, [index]))
            }
            guard units.count <= 4 else { continue }
            units.sort { $0.fret == $1.fret ? $0.strings[0] < $1.strings[0] : $0.fret < $1.fret }
            // A non-index barre and finger crossings are outside this simple model.
            if !barreStrings.isEmpty && units[0].strings != barreStrings { continue }
            var fingers = [Int?](repeating: nil, count: frets.count)
            for (index, unit) in units.enumerated() {
                for string in unit.strings { fingers[string] = index + 1 }
            }
            let barres: [ChordFingering.Barre]
            if let first = barreStrings.first, let last = barreStrings.last, let fret = frets[first] {
                barres = [.init(finger: 1, fret: fret, firstString: first, lastString: last)]
            } else { barres = [] }
            return ChordFingering(fingers: fingers, barres: barres, source: .estimated)
        }
        return nil
    }
}
