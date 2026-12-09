import Foundation
import GuitarTunerKit

func runChordVoicingSearchChecks(_ runner: CheckRunner) {
    runner.group("Chord shapes by tuning")
    let tunings: [TuningPreset] = [.standardGuitar, .dropD, .dadgad, .ostrich, .ukulele]
    for tuning in tunings {
        for quality: ChordQuality in [.major, .minor, .dominantSeventh] {
            let root: NoteName = tuning.id == TuningPreset.ostrich.id ? .d : .c
            let shapes = ChordVoicingSearch.find(root: root, quality: quality, tuning: tuning)
            if tuning.id != TuningPreset.ostrich.id || quality != .dominantSeventh {
                runner.expect(!shapes.isEmpty, "\(tuning.name) \(quality) has candidates")
            }
            for shape in shapes {
                runner.equal(shape.frets.count, tuning.strings.count, "string count matches tuning")
                runner.equal(shape.tuning.strings.map(\.midiNumber), tuning.strings.map(\.midiNumber), "uses current tuning")
                runner.expect(shape.hasAllDefiningTones, "all defining tones are present")
                runner.expect(shape.pitchClasses.isSubset(of: quality.pitchClasses(abovePitchClass: root.rawValue)), "no unrelated notes")
                let bass = shape.notes.map(\.midiNumber).min()
                runner.equal(bass.map { $0 % 12 }, root.rawValue, "root in bass")
                runner.expect(shape.frets.compactMap { $0 }.allSatisfy { $0 >= 0 && $0 <= 15 }, "frets are in range")
                let positive = shape.frets.compactMap { $0 }.filter { $0 > 0 }
                runner.expect(positive.isEmpty || (positive.max()! - positive.min()! <= 3), "fret span is bounded")
            }
            runner.equal(Set(shapes.map(\.frets)).count, shapes.count, "shapes are unique")
        }
    }
    runner.expect(ChordVoicingSearch.find(root: .c, quality: .major, tuning: .ostrich).isEmpty, "unplayable wide stretch is not offered")
    let eight = ChordVoicingSearch.find(root: .c, quality: .major, tuning: .eightStringStandard, limit: 3)
    runner.expect(!eight.isEmpty && eight.allSatisfy { $0.frets.count == 8 }, "eight-string tuning is supported")
    let standard = ChordVoicingSearch.find(root: .c, quality: .major, tuning: .standardGuitar)
    runner.expect(standard.contains { $0.frets == [nil, 3, 2, 0, 1, 0] }, "known open C is retained")
    runner.greater(Set(standard.map(\.baseFret)).count, 1, "multiple positions are available")
    let openC = standard.first { $0.frets == [nil, 3, 2, 0, 1, 0] }!
    runner.equal(ChordVoicingSearch.simpleFingering(for: openC), [nil, 3, 2, nil, 1, nil], "open C finger suggestion")
    runner.isNil(ChordVoicingSearch.simpleFingering(for: .init(id: "barre", root: .f, quality: .major,
        frets: [1, 3, 3, 2, 1, 1])), "ambiguous barre has no finger suggestion")
    runner.expect(ChordVoicingSearch.find(root: .c, quality: .major, tuning: .chromatic).isEmpty, "chromatic has no fixed strings")
    let capoTuning = TuningPreset(id: "capo", name: "capo", instrument: "Guitar", strings: TuningPreset.standardGuitar.strings(capoFret: 2))
    let capoShapes = ChordVoicingSearch.find(root: .d, quality: .major, tuning: capoTuning)
    runner.expect(!capoShapes.isEmpty && capoShapes.allSatisfy { $0.pitchClasses.isSubset(of: ChordQuality.major.pitchClasses(abovePitchClass: 2)) }, "capo uses sounding pitch")
}
