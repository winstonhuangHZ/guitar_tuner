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
    let cFingering = ChordVoicingSearch.fingering(for: openC)
    runner.equal(cFingering?.fingers, [nil, 3, 2, nil, 1, nil], "open C community fingering")
    runner.equal(cFingering?.source, .community, "open C identifies community source")
    let fFingering = ChordFingeringSolver.solve([1, 3, 3, 2, 1, 1])
    runner.equal(fFingering?.barres.count, 1, "F major has one barre")
    runner.equal(fFingering?.fingers, [1, 3, 4, 2, 1, 1], "F major finger assignment")
    runner.isNil(ChordFingeringSolver.solve([1, 0, 1, 2, 3, 4]), "barre cannot cross an open string")
    runner.isNil(ChordFingeringSolver.solve([1, nil, 1, 2, 3, 4]), "barre cannot cross a muted string")
    runner.isNil(ChordFingeringSolver.solve([1, 5, nil, nil, nil, nil]), "reject wide stretch")
    let am = ChordFingeringSolver.solve([nil, 0, 2, 2, 1, 0])
    runner.equal(am?.fingers, [nil, nil, 2, 3, 1, nil], "same-fret fingers can be separate")
    let foundF = ChordVoicingSearch.find(root: .f, quality: .major, tuning: .standardGuitar)
    let fShape = foundF.first { $0.frets == [1, 3, 3, 2, 1, 1] }
    runner.equal(fShape.flatMap { ChordVoicingSearch.fingering(for: $0) }?.source, .community, "F major community reference")
    runner.equal(fShape.flatMap { ChordVoicingSearch.fingering(for: $0) }?.fingers, [1, 3, 4, 2, 1, 1], "F reference finger numbers")
    runner.equal(fShape.flatMap { ChordVoicingSearch.fingering(for: $0) }?.barres.first?.firstString, 0, "F barre starts at sixth string")
    runner.equal(fShape.flatMap { ChordVoicingSearch.fingering(for: $0) }?.barres.first?.lastString, 5, "F barre ends at first string")
    let sameShapeAltered = ChordVoicing(id: "alternate", root: .c, quality: .major, tuning: .dadgad, frets: [nil, 3, 2, 0, 1, 0])
    runner.expect(ChordVoicingSearch.fingering(for: sameShapeAltered)?.source != .community, "community shape is not applied to alternate tuning")
    runner.expect(ChordVoicingSearch.find(root: .c, quality: .major, tuning: .chromatic).isEmpty, "chromatic has no fixed strings")
    let capoTuning = TuningPreset(id: "capo", name: "capo", instrument: "Guitar", strings: TuningPreset.standardGuitar.strings(capoFret: 2))
    let capoShapes = ChordVoicingSearch.find(root: .d, quality: .major, tuning: capoTuning)
    runner.expect(!capoShapes.isEmpty && capoShapes.allSatisfy { $0.pitchClasses.isSubset(of: ChordQuality.major.pitchClasses(abovePitchClass: 2)) }, "capo uses sounding pitch")
}
