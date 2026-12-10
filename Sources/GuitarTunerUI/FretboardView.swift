import GuitarTunerKit
import SwiftUI

/// A scrollable sounding-pitch map, with fret numbers relative to the capo.
struct FretboardView: View {
    @Bindable var controller: TunerController
    @State private var root: NoteName = .a
    @State private var scale: GuitarScale = .minorPentatonic
    @State private var showDegrees = false
    @State private var selected: String?
    private let frets = 0...24
    private var strings: [InstrumentString] { controller.preset.strings(capoFret: controller.capoFret).reversed() }

    var body: some View {
        ZStack {
            TunerTheme.background
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Scales & fretboard").font(.title2.weight(.semibold))
                    Text("Explore scale tones across the neck.").foregroundStyle(.secondary)
                    HStack {
                        Picker("Root", selection: $root) {
                            ForEach(NoteName.allCases, id: \.self) { note in
                                Text(note.sharpName).tag(note)
                            }
                        }
                        Picker("Scale", selection: $scale) {
                            ForEach(GuitarScale.allCases) { item in Text(item.rawValue).tag(item) }
                        }
                    }.tunerCard()
                    if strings.isEmpty {
                        Text("Choose a tuning with strings on the Tuner page to see the fretboard.")
                            .foregroundStyle(.secondary).tunerCard()
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("\(root.sharpName) \(scale.rawValue)").font(.headline)
                                Spacer()
                                Picker("Labels", selection: $showDegrees) {
                                    Text("Notes").tag(false)
                                    Text("Degrees").tag(true)
                                }.pickerStyle(.segmented).frame(maxWidth: 180)
                            }
                            Text("\(controller.preset.name)\(controller.capoFret > 0 ? " · Capo \(controller.capoFret)" : "") · frets relative to capo")
                                .font(.caption).foregroundStyle(.secondary)
                            ScrollView(.horizontal) { board }
                            HStack(spacing: 14) {
                                Label("Root", systemImage: "circle.fill").foregroundStyle(TunerTheme.accent)
                                Label("Scale tone", systemImage: "circle.fill").foregroundStyle(TunerTheme.flat)
                            }.font(.caption)
                            Text(selected ?? "Select a scale tone to hear it and see its sounding pitch.")
                                .font(.caption).foregroundStyle(.secondary)
                            if let message = controller.status.message {
                                Text(message).font(.caption).foregroundStyle(TunerTheme.sharp)
                            }
                        }.tunerCard()
                    }
                }.padding(20).frame(maxWidth: 800).frame(maxWidth: .infinity)
            }
        }
        .onChange(of: root) { _, _ in selected = nil }
        .onChange(of: scale) { _, _ in selected = nil }
        .onChange(of: controller.capoFret) { _, _ in selected = nil }
        .onChange(of: controller.preset.id) { _, _ in selected = nil }
    }

    private var board: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: 38)
                ForEach(Array(frets), id: \.self) { fret in
                    Text("\(fret)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 44, height: 28)
                }
            }
            ForEach(Array(strings.enumerated()), id: \.offset) { index, string in
                HStack(spacing: 0) {
                    Text(Note(midiNumber: string.midiNumber).name.sharpName).font(.caption.weight(.medium)).frame(width: 38)
                    ForEach(Array(frets), id: \.self) { fret in
                        let note = Note(midiNumber: string.midiNumber + fret)
                        let interval = scale.interval(for: note, root: root)
                        ZStack {
                            if fret > 0 {
                                Rectangle().fill(Color(red: 0.35, green: 0.24, blue: 0.17))
                                Rectangle().fill(Color.white.opacity(0.30))
                                    .frame(width: 2).frame(maxWidth: .infinity, alignment: .trailing)
                                if index == strings.count / 2 && [3, 5, 7, 9, 12, 15, 17, 19, 21, 24].contains(fret) {
                                    HStack(spacing: 5) {
                                        Circle().fill(Color.white.opacity(0.22)).frame(width: 6, height: 6)
                                        if fret == 12 || fret == 24 {
                                            Circle().fill(Color.white.opacity(0.22)).frame(width: 6, height: 6)
                                        }
                                    }
                                }
                            } else {
                                Rectangle().fill(Color(white: 0.83)).frame(width: 4)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                            Rectangle().fill(fret == 0 ? Color.black.opacity(0.3) : Color.white.opacity(0.65))
                                .frame(height: 1 + CGFloat(index) * 0.35)
                            if let interval {
                                Button {
                                    selected = "String \(index + 1) · fret \(fret) · \(note.description()) · degree \(GuitarScale.degree(interval))"
                                    controller.playReferenceTone(midiNumber: Double(note.midiNumber))
                                } label: {
                                    Text(showDegrees ? GuitarScale.degree(interval) : note.name.sharpName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 32, height: 32)
                                        .background(interval == 0 ? TunerTheme.accent : TunerTheme.flat, in: Circle())
                                        .frame(width: 44, height: 44)
                                }.buttonStyle(.plain)
                                    .accessibilityLabel("String \(index + 1), fret \(fret), \(note.description()), degree \(GuitarScale.degree(interval))")
                            }
                        }.frame(width: 44, height: 44)
                    }
                }
            }
        }.padding(.bottom, 4)
    }
}
