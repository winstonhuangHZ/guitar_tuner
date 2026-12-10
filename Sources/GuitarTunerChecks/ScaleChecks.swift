import GuitarTunerKit

func runScaleChecks(_ runner: CheckRunner) {
    runner.group("Scale fretboard")
    runner.equal(GuitarScale.minorPentatonic.intervals, [0, 3, 5, 7, 10], "minor pentatonic")
    runner.equal(GuitarScale.major.intervals, [0, 2, 4, 5, 7, 9, 11], "major scale")
    for scale in GuitarScale.allCases {
        runner.equal(Set(scale.intervals).count, scale.intervals.count, "unique scale intervals")
        for root in NoteName.allCases {
            for pitch in 0..<12 {
                let note = Note(midiNumber: 60 + pitch)
                let interval = (pitch - root.rawValue + 12) % 12
                runner.equal(scale.interval(for: note, root: root), scale.intervals.contains(interval) ? interval : nil, "transposed scale membership")
            }
        }
    }
    let capoString = TuningPreset.standardGuitar.strings(capoFret: 2)[0]
    runner.equal(Note(midiNumber: capoString.midiNumber).name, .fSharp, "capo sounding pitch")
}
