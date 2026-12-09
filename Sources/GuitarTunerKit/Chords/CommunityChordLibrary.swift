import Foundation

/// A mechanically filtered subset of chords-db. Upstream attributions are in ThirdParty/.
enum CommunityChordLibrary {
    struct Entry: Sendable {
        let root: Int
        let quality: ChordQuality
        let frets: [Int?]
        let fingers: [Int?]
    }
    static let entries: [Entry] = CommunityChordData.rows.split(separator: "\n").compactMap { row in
        let parts = row.split(separator: "|")
        guard parts.count == 4, let root = Int(parts[0]), let quality = ChordQuality(rawValue: String(parts[1])) else { return nil }
        let frets = parts[2].split(separator: ",").compactMap { Int($0) }
        let fingers = parts[3].split(separator: ",").compactMap { Int($0) }
        guard frets.count == 6, fingers.count == 6 else { return nil }
        return Entry(root: root, quality: quality, frets: frets.map { $0 < 0 ? nil : $0 },
                     fingers: fingers.map { $0 == 0 ? nil : $0 })
    }

    static func forChord(root: NoteName, quality: ChordQuality, tuning: TuningPreset) -> [Entry] {
        guard tuning.strings.map(\.midiNumber) == TuningPreset.standardGuitar.strings.map(\.midiNumber) else { return [] }
        return entries.filter { $0.root == root.rawValue && $0.quality == quality }
    }

    static func fingering(for voicing: ChordVoicing) -> ChordFingering? {
        guard let entry = forChord(root: voicing.root, quality: voicing.quality, tuning: voicing.tuning)
            .first(where: { $0.frets == voicing.frets }) else { return nil }
        var barres: [ChordFingering.Barre] = []
        for finger in 1...4 {
            let indices = entry.fingers.indices.filter { entry.fingers[$0] == finger }
            if let first = indices.first, let last = indices.last, first != last, let fret = entry.frets[first] {
                barres.append(.init(finger: finger, fret: fret, firstString: first, lastString: last))
            }
        }
        return ChordFingering(fingers: entry.fingers, barres: barres, source: .community)
    }
}
