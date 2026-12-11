import GuitarTunerKit
import SwiftUI

/// Root view: the tuner and the chord practice mode share one audio engine, so switching
/// tabs keeps the microphone stream (and the tuning) alive.
public struct AppView: View {
    public enum Mode: String, CaseIterable, Identifiable {
        case tuner
        case chords
        case fretboard
        case metronome
        case practice

        public var id: String { rawValue }

        var title: String {
            switch self {
            case .tuner: "Tuner"
            case .chords: "Chords"
            case .fretboard: "Scales"
            case .metronome: "Metronome"
            case .practice: "Practice"
            }
        }

        var symbol: String {
            switch self {
            case .tuner: "tuningfork"
            case .chords: "guitars"
            case .fretboard: "music.note.list"
            case .metronome: "metronome"
            case .practice: "chart.line.uptrend.xyaxis"
            }
        }
    }

    @Bindable public var controller: TunerController
    @State private var mode: Mode = .tuner
    @State private var showsSettings = false
    @AppStorage("hasSeenToolkitGuide") private var guideSeen = false
    @State private var showsGuide = false

    public init(controller: TunerController, initialMode: Mode = .tuner) {
        self.controller = controller
        _mode = State(initialValue: initialMode)
    }

    public var body: some View {
        workspace
            .task { if !guideSeen { showsGuide = true } }
            .sheet(isPresented: $showsGuide, onDismiss: { guideSeen = true }) { guide }
    }

    @ViewBuilder
    private var workspace: some View {
        #if os(macOS)
        MacWorkspaceView(controller: controller, initialMode: mode)
        #else
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases) { mode in
                        Label(mode.title, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Button {
                    showsSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background(TunerTheme.surface, in: Circle())
                        .overlay(Circle().strokeBorder(TunerTheme.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .background(TunerTheme.canvas)

            switch mode {
            case .tuner:
                TunerView(controller: controller)
            case .chords:
                ChordToolsView(controller: controller)
            case .fretboard:
                FretboardView(controller: controller)
            case .metronome:
                MetronomeView(controller: controller)
            case .practice:
                PracticeToolsView(controller: controller)
            }
        }
        .tint(TunerTheme.accent)
        .sheet(isPresented: $showsSettings) {
            SettingsView(controller: controller)
        }
        #endif
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Set up your tuner").font(.system(.title2, design: .rounded).weight(.semibold))
            Picker("Tuning", selection: $controller.preset) {
                ForEach(TuningPreset.all + controller.customPresets) { preset in
                    Text("\(preset.instrument) · \(preset.name)").tag(preset)
                }
            }
            Text("Start tuning when you’re ready to use the microphone. Shape quizzes and listening exercises are available from Practice without microphone access.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Continue") {
                guideSeen = true
                showsGuide = false
            }.buttonStyle(ToolkitButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
        }
        .tunerCard()
        .padding(20)
        .frame(idealWidth: 460)
        .background(TunerTheme.background)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
    }

}
