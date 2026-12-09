import Foundation

/// Bounded search for candidate shapes. Frets are relative to the supplied open strings.
public enum ChordVoicingSearch {
    public static func find(root: NoteName, quality: ChordQuality, tuning: TuningPreset, limit: Int = 24) -> [ChordVoicing] {
        let count = tuning.strings.count
        guard (2...8).contains(count), limit > 0 else { return [] }
        let allowed = quality.pitchClasses(abovePitchClass: root.rawValue)
        let required = Set(quality.intervals.filter { $0 % 12 != 7 }.map { (root.rawValue + $0) % 12 })
        var seen = Set<[Int?]>()
        var result: [ChordVoicing] = []

        // Keep known shapes first when their actual open-string pitches match.
        if tuning.strings.map(\.midiNumber) == TuningPreset.standardGuitar.strings.map(\.midiNumber) {
            for known in ChordLibrary.guitar where known.root == root && known.quality == quality {
                seen.insert(known.frets)
                result.append(known)
            }
        }

        for base in 1...12 {
            if Task.isCancelled { return [] }
            var candidates: [(voicing: ChordVoicing, score: Int)] = []
            var frets = [Int?](repeating: nil, count: count)
            func search(_ index: Int, _ pitches: Set<Int>, _ pressed: Int, _ sounding: Int) {
                guard !Task.isCancelled else { return }
                if index == count {
                    guard sounding >= min(3, count), pressed <= 4, required.isSubset(of: pitches),
                          pitches.contains(root.rawValue), seen.insert(frets).inserted else { return }
                    let actual = zip(tuning.strings, frets).compactMap { string, fret in fret.map { string.midiNumber + $0 } }
                    // Root-position candidates avoid presenting inversions under an unqualified name.
                    guard let lowest = actual.min(), lowest % 12 == root.rawValue else { return }
                    let positives = frets.compactMap { $0 }.filter { $0 > 0 }
                    let span = (positives.max() ?? 0) - (positives.min() ?? 0)
                    let id = "generated-\(root.rawValue)-\(quality.rawValue)-" + frets.map { $0.map(String.init) ?? "x" }.joined(separator: "-")
                    let voicing = ChordVoicing(id: id, root: root, quality: quality, tuning: tuning,
                        frets: frets, baseFret: max(1, positives.min() ?? 1))
                    let score = (count - sounding) * 5 + pressed * 2 + span
                    candidates.append((voicing, score))
                    return
                }
                let string = tuning.strings[index]
                frets[index] = nil
                search(index + 1, pitches, pressed, sounding)
                let choices = [0] + Array(base...(base + 3))
                for fret in choices where allowed.contains((string.midiNumber + fret) % 12) {
                    guard pressed + (fret > 0 ? 1 : 0) <= 4 else { continue }
                    frets[index] = fret
                    search(index + 1, pitches.union([(string.midiNumber + fret) % 12]),
                           pressed + (fret > 0 ? 1 : 0), sounding + 1)
                }
                frets[index] = nil
            }
            search(0, [], 0, 0)
            candidates.sort { $0.score == $1.score ? $0.voicing.id < $1.voicing.id : $0.score < $1.score }
            // Spread results across the neck rather than filling the list with one position.
            result.append(contentsOf: candidates.prefix(3).map(\.voicing))
            if result.count >= limit { break }
        }
        return Array(result.prefix(limit))
    }

    /// Conservative suggestion only: one distinct fret per finger, no inferred barre.
    public static func simpleFingering(for voicing: ChordVoicing) -> [Int?]? {
        let pressed = voicing.frets.enumerated().compactMap { index, fret -> (Int, Int)? in
            guard let fret, fret > 0 else { return nil }
            return (index, fret)
        }
        guard !pressed.isEmpty, pressed.count <= 4,
              Set(pressed.map { $0.1 }).count == pressed.count,
              (pressed.map { $0.1 }.max() ?? 0) - (pressed.map { $0.1 }.min() ?? 0) <= 3 else { return nil }
        var result = [Int?](repeating: nil, count: voicing.frets.count)
        for (finger, item) in pressed.sorted(by: { $0.1 < $1.1 }).enumerated() {
            result[item.0] = finger + 1
        }
        return result
    }
}
