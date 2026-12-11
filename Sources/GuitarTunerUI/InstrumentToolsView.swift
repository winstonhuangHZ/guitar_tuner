import GuitarTunerKit
import SwiftUI

struct InstrumentToolsView: View {
    let controller: TunerController
    @State private var tool = 0
    @State private var stringID = 0
    @State private var stage = 0
    @State private var readings: [Double] = []
    @State private var open: Double?
    @State private var trials: [Double] = []
    @State private var owner = UUID()
    @State private var adjustable = false
    @State private var semitones = 0
    @State private var length = 64.8
    @State private var mass = 0.0
    @State private var input = NoteName.c
    @State private var quality = ChordQuality.major
    @State private var inverse = false
    @State private var signature = 0
    @State private var minor = false

    var body: some View {
        ToolkitPage(title: "Instrument Tools") {
            ToolkitChoiceGroup(title: "Tool", selection: $tool, values: [0, 1, 2, 3]) { Text(["Intonation", "String Tension", "Capo Calculator", "Circle of Fifths"][$0]) }
            ToolkitSection(title: LocalizedStringKey(["Intonation", "String tension", "Capo calculator", "Circle of fifths"][tool])) {
                switch tool {
                case 0: intonation
                case 1: tension
                case 2: capo
                default: fifths
                }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .toggleStyle(ToolkitToggleStyle())
        .task(id: stage) {
            if stage == 1 || stage == 3 { await controller.requestCapture(for: owner) }
        }
        .onDisappear { cancelMeasurement() }
        .onChange(of: controller.selection) { _, _ in resetIntonation() }
        .onChange(of: tool) { _, _ in cancelMeasurement() }
        .onChange(of: stringID) { _, _ in resetIntonation() }
        .onChange(of: controller.reading.timestamp) { _, _ in collect() }
    }

    private var strings: [InstrumentString] {
        controller.preset.strings(capoFret: controller.capoFret)
    }

    @ViewBuilder
    private var intonation: some View {
        if strings.isEmpty || controller.capoFret != 0 {
            Text("Select a string tuning and remove the capo to check intonation.")
        } else {
            Picker("String", selection: $stringID) {
                ForEach(strings) { Text($0.detailedName).tag($0.id) }
            }
            if stage == 0 {
                Button("Measure open string") { measure(1) }
            } else if stage == 2 {
                Button("Measure fretted 12th fret") { measure(3) }
            } else {
                Text(stage == 1 ? "Play the open string" : "Fret the string at the 12th fret and play")
                Text(controller.status.message ?? "Collecting stable readings…")
                Button("Cancel") { cancelMeasurement() }
            }
            Toggle("Adjustable saddle", isOn: $adjustable)
            if let recent = trials.last {
                Text("12th fret  \(recent, specifier: "%+.1f")¢").font(.system(.title, design: .rounded).weight(.semibold))
                Text("Stable pitch samples · \(trials.count) trial(s)")
                if let min = trials.min(), let max = trials.max(), trials.count > 1 {
                    Text("Repeat spread \(max - min, specifier: "%.1f")¢")
                }
                if adjustable, abs(recent) > 2 {
                    Text(recent > 0 ? "Lengthen the string at the saddle and retune." : "Shorten the string at the saddle and retune.")
                }
            }
        }
    }

    @ViewBuilder
    private var tension: some View {
        Picker("String", selection: $stringID) {
            ForEach(strings) { Text($0.detailedName).tag($0.id) }
        }
        Stepper("Retune by \(semitones) semitones", value: $semitones, in: -24...24)
        Text(InstrumentCalculations.tensionRatio(semitones: Double(semitones)) - 1,
             format: .percent.sign(strategy: .always()).precision(.fractionLength(1)))
        TextField("Scale length (cm)", value: $length, format: .number)
        TextField("Mass per meter (g/m)", value: $mass, format: .number)
        if let string = controller.preset.string(id: stringID),
           let newtons = InstrumentCalculations.tensionNewtons(
            massPerMeter: mass / 1000, scaleMeters: length / 100,
            hertz: NoteMath.frequency(midiNumber: Double(string.midiNumber + semitones),
                                       referencePitch: controller.referencePitch)) {
            LabeledContent("Retuned tension") { Text("\(newtons, specifier: "%.1f") N") }
        }
    }

    @ViewBuilder
    private var capo: some View {
        Stepper("Capo fret \(controller.capoFret)",
                value: Binding(get: { controller.capoFret }, set: { controller.capoFret = $0 }), in: 0...12)
        Toggle("Start with sounding pitch", isOn: $inverse)
        Picker(inverse ? "Sounding root" : "Shape root", selection: $input) {
            ForEach(NoteName.allCases, id: \.self) { Text($0.sharpName).tag($0) }
        }
        Picker("Chord quality", selection: $quality) {
            ForEach(ChordQuality.allCases, id: \.self) { Text($0.displayName).tag($0) }
        }
        let converted = InstrumentCalculations.transpose(input, by: inverse ? -controller.capoFret : controller.capoFret)
        LabeledContent(inverse ? "Shape" : "Sounds", value: converted.sharpName + quality.symbol)
        LabeledContent(inverse ? "Shape key tonic" : "Sounding key tonic", value: converted.sharpName)
    }

    @ViewBuilder
    private var fifths: some View {
        Picker("Key", selection: $signature) {
            ForEach(FifthsKey.all) { key in
                Text(minor ? "\(key.minor) minor" : "\(key.major) major").tag(key.signature)
            }
        }
        Toggle("Minor key", isOn: $minor)
        if let key = FifthsKey.all.first(where: { $0.signature == signature }) {
            LabeledContent("Key signature", value: signature == 0 ? "No accidentals" : "\(abs(signature)) \(signature > 0 ? "sharps" : "flats")")
            LabeledContent("Relative key", value: minor ? "\(key.major) major" : "\(key.minor) minor")
            ForEach(Array(key.chords(minor: minor).enumerated()), id: \.offset) { index, chord in
                LabeledContent((minor ? ["i", "ii°", "III", "iv", "v", "VI", "VII"] : ["I", "ii", "iii", "IV", "V", "vi", "vii°"])[index], value: chord)
            }
        }
    }

    private func measure(_ target: Int) {
        guard strings.indices.contains(stringID) else { return }
        readings = []
        stage = target
    }

    private func collect() {
        guard (stage == 1 || stage == 3), strings.indices.contains(stringID) else { return }
        let reading = controller.reading
        let expected = strings[stringID].frequency(referencePitch: controller.referencePitch) * (stage == 3 ? 2 : 1)
        guard let raw = reading.rawFrequency, raw > 0, !reading.isHeld, reading.clarity >= 0.8,
              abs(1200 * log2(raw / expected)) < 85 else { readings = []; return }
        if let first = readings.first, abs(1200 * log2(raw / first)) > 3 { readings = [] }
        readings.append(raw)
        guard readings.count >= 8 else { return }
        let measured = readings.sorted()[readings.count / 2]
        if stage == 1 {
            open = measured
            stage = 2
        } else {
            if let open, let cents = InstrumentCalculations.intonationCents(open: open, fretted: measured) {
                trials.append(cents)
            }
            stage = 0
        }
        controller.releaseCapture(for: owner)
    }

    private func cancelMeasurement() {
        stage = 0
        readings = []
        controller.releaseCapture(for: owner)
    }

    private func resetIntonation() {
        cancelMeasurement()
        open = nil
        trials = []
        if !strings.indices.contains(stringID) { stringID = 0 }
    }
}
