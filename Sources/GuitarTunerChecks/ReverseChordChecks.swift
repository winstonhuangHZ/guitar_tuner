import GuitarTunerKit

func runReverseChordChecks(_ runner: CheckRunner) {
    runner.group("Reverse chord finder")
    let tuning = TuningPreset.standardGuitar
    func notes(_ frets: [Int?], capo: Int = 0) -> [Note] {
        zip(tuning.strings(capoFret: capo), frets).compactMap { string, fret in
            fret.map { Note(midiNumber: string.midiNumber + $0) }
        }
    }
    let g = ReverseChordFinder.find(notes: notes([3, 2, 0, 0, 0, 3]))
    runner.equal(g.first?.name, "G", "G major example")
    let inversion = ReverseChordFinder.find(notes: notes([nil, nil, 2, 0, 1, 0]))
    runner.expect(inversion.contains { $0.name == "C/E" }, "C major inversion")
    let capo = ReverseChordFinder.find(notes: notes([3, 2, 0, 0, 0, 3], capo: 2))
    runner.expect(capo.contains { $0.name == "A" }, "capo transposition")
    runner.expect(ReverseChordFinder.find(notes: []).isEmpty, "empty input")
    runner.expect(ReverseChordFinder.find(notes: [Note(midiNumber: 60)]).isEmpty, "one pitch class")
    let ambiguous = ReverseChordFinder.find(notes: [48, 52, 55, 57].map(Note.init(midiNumber:)))
    runner.expect(ambiguous.contains { $0.name == "C6" } && ambiguous.contains { $0.name == "Am7/C" }, "ambiguous names")
}
