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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 5) {
                    ForEach(Mode.allCases) { item in
                        Button { mode = item } label: {
                            VStack(spacing: 4) {
                                Image(systemName: item.symbol)
                                Text(ToolkitStrings.text(item.title)).font(.caption2)
                            }
                            .padding(.vertical, 5)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(ToolkitButtonStyle(prominent: mode == item))
                        .accessibilityAddTraits(mode == item ? .isSelected : [])
                    }
                    Button { showsSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .buttonStyle(ToolkitButtonStyle())
                    .accessibilityLabel(ToolkitStrings.text("Settings"))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .background(TunerTheme.surface)
            .overlay(alignment: .top) { Rectangle().fill(TunerTheme.hairline).frame(height: 1) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(ToolkitStrings.text("Workspace"))
        }
        .tint(TunerTheme.accent)
        .sheet(isPresented: $showsSettings) {
            SettingsView(controller: controller)
        }
        #endif
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(ToolkitStrings.text("Set up your tuner")).toolkitPageTitle()
            Picker(ToolkitStrings.text("Tuning"), selection: $controller.preset) {
                ForEach(TuningPreset.all + controller.customPresets) { preset in
                    Text("\(preset.instrument) · \(preset.name)").tag(preset)
                }
            }
            Text(ToolkitStrings.text("Start tuning when you’re ready to use the microphone. Shape quizzes and listening exercises are available from Practice without microphone access."))
                .fixedSize(horizontal: false, vertical: true)
            Button(ToolkitStrings.text("Continue")) {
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
