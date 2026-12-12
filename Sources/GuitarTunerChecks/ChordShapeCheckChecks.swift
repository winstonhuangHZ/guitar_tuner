import GuitarTunerKit

func runChordShapeCheckChecks(_ runner: CheckRunner) {
    runner.group("Hands-free chord shape check")
    let e = ChordLibrary.voicing(id: "E")!
    let c = ChordLibrary.voicing(id: "C")!
    let referencePitch = 442.0
    var time = 1.0
    func session(_ shape: ChordVoicing, rms: Double = 0.012) -> ChordShapeCheck {
        ChordShapeCheck(voicing: shape, referencePitch: referencePitch, startedAt: time, initialRMS: rms)
    }

    func frame(_ check: inout ChordShapeCheck, _ midi: Int? = nil, rms: Double = 0.012,
               clarity: Double = 0.9, held: Bool = false, playback: Bool = false) {
        time += 0.05
        let hz = midi.map { NoteMath.frequency(midiNumber: Double($0), referencePitch: referencePitch) }
        check.ingest(TunerReading(frequency: hz, rawFrequency: hz, clarity: clarity, rms: rms,
                                  gate: 0.003, isHeld: held, timestamp: time), playback: playback)
    }

    func quiet(_ check: inout ChordShapeCheck) {
        for _ in 0..<3 { frame(&check, rms: 0.001) }
    }

    func pluck(_ check: inout ChordShapeCheck, _ midi: Int) {
        for _ in 0..<3 { frame(&check, midi) }
    }

    var check = session(e)
    runner.equal(check.steps.map(\.stringNumber), [6, 5, 4, 3, 2, 1], "E checks all six strings in physical order")
    runner.equal(check.steps.map { $0.note.midiNumber }, [40, 47, 52, 56, 59, 64], "E uses its fretted rather than open-string pitches")
    pluck(&check, 40)
    runner.equal(check.completed, 0, "a pitch already sounding when Start was pressed cannot score")
    quiet(&check)
    for _ in 0..<4 { frame(&check, 40, held: true) }
    runner.equal(check.completed, 0, "held frames cannot score")
    quiet(&check)
    for _ in 0..<4 { frame(&check, 40, clarity: 0.35) }
    runner.equal(check.completed, 0, "noise and low clarity cannot score")
    quiet(&check)
    pluck(&check, 52)
    runner.equal(check.completed, 0, "a confident wrong octave stays on the same string")
    runner.equal(check.heardWrongNote?.midiNumber, 52, "the retry shows the octave actually heard")
    quiet(&check)
    for _ in 0..<4 { frame(&check, 40, playback: true) }
    pluck(&check, 40)
    runner.equal(check.completed, 0, "reference playback and its continuing tail cannot score")
    quiet(&check)
    frame(&check, 52, rms: 0.012)
    pluck(&check, 40)
    runner.equal(check.completed, 1, "one provisional attack frame does not veto three stable correct frames")
    for midi in [47, 52, 56, 59, 64] {
        quiet(&check)
        pluck(&check, midi)
    }
    runner.equal(check.completed, 6, "E completes hands-free")
    runner.isNil(check.current, "the completed session has no target")

    let capoTuning = TuningPreset(id: "capoed", name: "Capo 2", instrument: "Guitar", strings: c.tuning.strings(capoFret: 2))
    let capoC = ChordVoicing(id: c.id, root: .d, quality: c.quality, tuning: capoTuning, frets: c.frets)
    let capoCheck = session(capoC)
    runner.equal(capoCheck.steps.map(\.stringNumber), [5, 4, 3, 2, 1], "muted sixth string is skipped")
    runner.equal(capoCheck.steps.map { $0.note.midiNumber }, [50, 54, 57, 62, 66], "capo is reflected once")

    let unison = ChordVoicing(id: "unison", root: .e, quality: .power, frets: [nil, nil, nil, nil, 5, 0])
    var repeatCheck = session(unison)
    quiet(&repeatCheck)
    pluck(&repeatCheck, 64)
    for rms in [0.011, 0.010, 0.008, 0.007, 0.006] {
        frame(&repeatCheck, 64, rms: rms)
    }
    runner.equal(repeatCheck.completed, 1, "one unison pluck cannot answer both strings")
    pluck(&repeatCheck, 64)
    runner.equal(repeatCheck.completed, 2, "a new onset can score the same pitch without a mute gap")

    quiet(&check)
    var restarted = session(e)
    let hz = NoteMath.frequency(midiNumber: 40, referencePitch: referencePitch)
    let lastRunFrame = TunerReading(frequency: hz, rawFrequency: hz, clarity: 1, rms: 0.04,
                                    gate: 0.003, timestamp: time - 0.05)
    for _ in 0..<3 { restarted.ingest(lastRunFrame, playback: false) }
    pluck(&restarted, 40)
    runner.equal(restarted.completed, 0, "cancelling and restarting discards old frames and onset evidence")
}
