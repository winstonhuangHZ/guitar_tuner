import GuitarTunerKit
import SwiftUI

/// A scrollable sounding-pitch map, with fret numbers relative to the capo.
struct FretboardView: View {
    @Bindable var controller: TunerController
    @State private var root: NoteName = .a
    @State private var scale: GuitarScale = .minorPentatonic
    @State private var showDegrees = false
    @State private var selected: String?
    @State private var upperFrets = false
    private let rootColor = Color(white: 0.14)
    private let toneColor = Color(white: 0.88)
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    private let boardColor = TunerTheme.surface
    private var displayedFrets: [Int] { leftHanded ? Array(frets.reversed()) : Array(frets) }
    private let lineColor = Color(white: 0.35)
    private var frets: ClosedRange<Int> { upperFrets ? 13...24 : 0...12 }

    // Consecutive equal-tempered fret spaces shrink by the twelfth root of two.
    // Each range is scaled independently so both octaves remain readable.
    private func fretWidth(_ fret: Int) -> CGFloat {
        guard fret > 0 else { return 44 }
        return (upperFrets ? 96 : 48) * pow(2.0, -CGFloat(fret - 1) / 12.0)
    }
    private var strings: [InstrumentString] { controller.preset.strings(capoFret: controller.capoFret).reversed() }

    var body: some View {
        ZStack {
            TunerTheme.background
            #if os(macOS)
            macLayout
            #else
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Fretboard").font(.title2.weight(.semibold))
                    Text("\(controller.preset.name) · \(controller.capoFret == 0 ? "No capo" : "Capo \(controller.capoFret)")").foregroundStyle(.secondary)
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
                            Text(scale.intervals.compactMap { NoteName(rawValue: (root.rawValue + $0) % 12)?.sharpName }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                            if controller.capoFret > 0 {
                                Text("Frets are relative to the capo; notes show sounding pitch.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Picker("Fret range", selection: $upperFrets) {
                                Text("0–12").tag(false)
                                Text("13–24").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 200)
                            Text("Each range is scaled to fit; fret spacing remains proportional.")
                                .font(.caption).foregroundStyle(.secondary)
                            ScrollView(.horizontal) { board }
                            HStack(spacing: 14) {
                                Label("Root", systemImage: "circle.fill").foregroundStyle(rootColor)
                                Label("Scale tone", systemImage: "circle.fill").foregroundStyle(Color(white: 0.50))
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
            #endif
        }
        .onChange(of: root) { _, _ in selected = nil }
        .onChange(of: scale) { _, _ in selected = nil }
        .onChange(of: controller.capoFret) { _, _ in selected = nil }
        .onChange(of: controller.preset.id) { _, _ in selected = nil }
    }

    #if os(macOS)
    private var macLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Fretboard").font(.title2.weight(.semibold))
                Text("\(controller.preset.name) · \(controller.capoFret == 0 ? "No capo" : "Capo \(controller.capoFret)")")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            HStack(spacing: 12) {
                Picker("Root", selection: $root) { ForEach(NoteName.allCases, id: \.self) { Text($0.sharpName).tag($0) } }.frame(maxWidth: 150)
                Picker("Scale", selection: $scale) { ForEach(GuitarScale.allCases) { Text($0.rawValue).tag($0) } }.frame(maxWidth: 280)
                Spacer()
                Picker("Labels", selection: $showDegrees) { Text("Notes").tag(false); Text("Degrees").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 150)
            }
            if strings.isEmpty {
                Text("Choose a tuning with strings on the Tuner page to see the fretboard.").foregroundStyle(.secondary)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(root.sharpName) \(scale.rawValue)").font(.headline)
                        Text(scale.intervals.compactMap { NoteName(rawValue: (root.rawValue + $0) % 12)?.sharpName }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Fret range", selection: $upperFrets) { Text("0–12").tag(false); Text("13–24").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 150)
                }
                ScrollView(.horizontal) { board }.frame(maxWidth: .infinity, alignment: .center)
                HStack {
                    Label("Root", systemImage: "circle.fill").foregroundStyle(rootColor)
                    Label("Scale tone", systemImage: "circle.fill").foregroundStyle(Color(white: 0.50))
                    Spacer()
                    Text(selected ?? "Select a note to hear it").foregroundStyle(.secondary)
                }.font(.caption)
                if controller.capoFret > 0 { Text("Frets relative to capo; notes show sounding pitch.").font(.caption).foregroundStyle(.secondary) }
                if let message = controller.status.message { Text(message).font(.caption).foregroundStyle(TunerTheme.sharp) }
            }
            Spacer(minLength: 0)
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    #endif

    private var board: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: 38)
                ForEach(displayedFrets, id: \.self) { fret in
                    Text("\(fret)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: fretWidth(fret), height: 28)
                }
            }
            ForEach(Array(strings.enumerated()), id: \.offset) { index, string in
                HStack(spacing: 0) {
                    Text(Note(midiNumber: string.midiNumber).name.sharpName).font(.caption.weight(.medium)).frame(width: 38)
                    ForEach(displayedFrets, id: \.self) { fret in
                        let note = Note(midiNumber: string.midiNumber + fret)
                        let interval = scale.interval(for: note, root: root)
                        ZStack {
                            if fret > 0 {
                                Rectangle().fill(boardColor)
                                Rectangle().fill(lineColor.opacity(0.25))
                                    .frame(width: 2).frame(maxWidth: .infinity, alignment: leftHanded ? .leading : .trailing)
                                if index == strings.count / 2 && [3, 5, 7, 9, 12, 15, 17, 19, 21, 24].contains(fret) {
                                    HStack(spacing: 5) {
                                        Circle().fill(lineColor.opacity(0.25)).frame(width: 6, height: 6)
                                        if fret == 12 || fret == 24 {
                                            Circle().fill(lineColor.opacity(0.25)).frame(width: 6, height: 6)
                                        }
                                    }
                                }
                            } else {
                                Rectangle().fill(lineColor.opacity(0.8)).frame(width: 4)
                                    .frame(maxWidth: .infinity, alignment: leftHanded ? .leading : .trailing)
                            }
                            Rectangle().fill(lineColor.opacity(0.55))
                                .frame(height: 1 + CGFloat(index) * 0.35)
                            if let interval {
                                Button {
                                    selected = "String \(index + 1) · fret \(fret) · \(note.description()) · degree \(GuitarScale.degree(interval))"
                                    controller.playReferenceTone(midiNumber: Double(note.midiNumber))
                                } label: {
                                    Text(showDegrees ? GuitarScale.degree(interval) : note.name.sharpName)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.65)
                                        .foregroundStyle(interval == 0 ? TunerTheme.onAccent : rootColor)
                                        .frame(width: min(32, fretWidth(fret) - 2), height: min(32, fretWidth(fret) - 2))
                                        .background(interval == 0 ? rootColor : toneColor, in: Circle())
                                        .overlay(Circle().strokeBorder(interval == 0 ? Color.clear : lineColor.opacity(0.35), lineWidth: 1))
                                        .frame(width: fretWidth(fret), height: 44)
                                }.buttonStyle(.plain)
                                    .accessibilityLabel("String \(index + 1), fret \(fret), \(note.description()), degree \(GuitarScale.degree(interval))")
                            }
                        }.frame(width: fretWidth(fret), height: 44)
                    }
                }
            }
        }.padding(.bottom, 4)
    }
}
