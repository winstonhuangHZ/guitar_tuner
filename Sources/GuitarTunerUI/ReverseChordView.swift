import GuitarTunerKit
import SwiftUI

struct ReverseChordView: View {
    @Bindable var controller: TunerController
    @State private var frets: [Int] = [] // -1 is muted, 0 is open
    private var strings: [InstrumentString] { controller.preset.strings(capoFret: controller.capoFret) }
    private var notes: [Note] {
        zip(strings, frets).compactMap { string, fret in
            fret < 0 ? nil : Note(midiNumber: string.midiNumber + fret)
        }
    }
    private var matches: [ReverseChordFinder.Match] { ReverseChordFinder.find(notes: notes) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Find a chord").font(.title2.weight(.semibold))
                Text("Choose a fret for each string, from lowest to highest. X mutes a string.")
                    .foregroundStyle(.secondary)
                if strings.isEmpty {
                    Text("Choose a tuning with strings on the Tuner page.").tunerCard()
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("\(controller.preset.name)\(controller.capoFret > 0 ? " · Capo \(controller.capoFret)" : "") · frets relative to capo")
                            .font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 10)], spacing: 12) {
                            ForEach(Array(strings.enumerated()), id: \.offset) { index, string in
                                VStack(spacing: 6) {
                                    Text(Note(midiNumber: string.midiNumber).description()).font(.caption)
                                    Picker("String \(strings.count - index)", selection: binding(for: index)) {
                                        Text("X").tag(-1)
                                        ForEach(0...24, id: \.self) { fret in Text("\(fret)").tag(fret) }
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: .infinity)
                                }
                            }
                        }
                        Button("Clear all") { frets = Array(repeating: -1, count: strings.count) }
                    }.tunerCard()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Sounding notes").tunerSectionTitle()
                        Text(notes.isEmpty ? "No strings selected" : notes.map { $0.description() }.joined(separator: " · "))
                            .font(.headline)
                        Divider()
                        if matches.isEmpty {
                            Text(notes.isEmpty ? "Choose frets to find a chord." : "No exact match in the chord library. Try another fingering.")
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Possible chords").tunerSectionTitle()
                            ForEach(matches) { match in
                                HStack {
                                    Text(match.name).font(.title3.weight(.semibold))
                                    Text(match.quality.displayName).foregroundStyle(.secondary)
                                    Spacer()
                                    if match.bass != match.root { Text("Bass: \(match.bass.sharpName)").font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                            Text("Matches use the complete set of sounding pitch classes; slash names show the lowest note.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.tunerCard()
                }
            }.padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .background(TunerTheme.canvas)
        .onAppear { reset() }
        .onChange(of: controller.preset.id) { _, _ in reset() }
    }

    private func reset() { frets = Array(repeating: -1, count: strings.count) }
    private func binding(for index: Int) -> Binding<Int> {
        Binding(get: { frets.indices.contains(index) ? frets[index] : -1 }, set: { value in
            guard frets.indices.contains(index) else { return }
            frets[index] = value
        })
    }
}
