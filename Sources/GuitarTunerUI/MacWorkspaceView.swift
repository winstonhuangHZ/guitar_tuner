#if os(macOS)
import GuitarTunerKit
import SwiftUI

struct MacWorkspaceView: View {
    enum Page: String, Hashable, Identifiable {
        case tuner, metronome, fretboard, chords, findChord, progressions, bend, games, ear, journal, tools
        var id: String { rawValue }
        var title: String {
            switch self {
            case .tuner: "Tuner"
            case .metronome: "Metronome"
            case .fretboard: "Fretboard"
            case .chords: "Chord library"
            case .findChord: "Find chord"
            case .progressions: "Progressions"
            case .bend: "Bend trainer"
            case .games: "Games"
            case .ear: "Ear Training"
            case .journal: "Practice Journal"
            case .tools: "Instrument Tools"
            }
        }
        var symbol: String {
            switch self {
            case .tuner: "tuningfork"
            case .metronome: "metronome"
            case .fretboard: "square.grid.3x3"
            case .chords: "book"
            case .findChord: "magnifyingglass"
            case .progressions: "music.note.list"
            case .bend: "chart.line.uptrend.xyaxis"
            case .games: "gamecontroller"
            case .ear: "ear"
            case .journal: "book.closed"
            case .tools: "wrench.and.screwdriver"
            }
        }
    }
    @Bindable var controller: TunerController
    @State private var selection: Page?
    @State private var showsSettings = false

    init(controller: TunerController, initialMode: AppView.Mode) {
        self.controller = controller
        let page: Page = switch initialMode {
        case .tuner: .tuner
        case .metronome: .metronome
        case .fretboard: .fretboard
        case .chords: .chords
        case .practice: .progressions
        }
        _selection = State(initialValue: page)
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                Label(ToolkitStrings.text("Guitar Toolkit"), systemImage: "tuningfork")
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .accessibilityAddTraits(.isHeader)
                List(selection: $selection) {
                    Section(ToolkitStrings.text("Workspace")) {
                        row(.tuner)
                        row(.metronome)
                    }
                    Section(ToolkitStrings.text("Theory")) {
                        row(.fretboard)
                        row(.chords)
                        row(.findChord)
                        row(.tools)
                    }
                    Section(ToolkitStrings.text("Practice")) {
                        row(.progressions)
                        row(.bend)
                        row(.games)
                        row(.ear)
                        row(.journal)
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                Button { showsSettings = true } label: {
                    Label(ToolkitStrings.text("Settings"), systemImage: "gearshape")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8).padding(.bottom, 10)
            }
            .background(TunerTheme.surface)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } detail: {
            Group {
                switch selection ?? .tuner {
                case .tuner: TunerView(controller: controller)
                case .metronome: MetronomeView(controller: controller)
                case .fretboard: FretboardView(controller: controller)
                case .chords: ChordPracticeView(controller: controller)
                case .findChord: ReverseChordView(controller: controller)
                case .progressions: PracticeProgressView(controller: controller)
                case .bend: BendTrainerView(controller: controller)
                case .games: GameHubView(controller: controller).id(Page.games)
                case .ear: LearningView(controller: controller, modes: LearningMode.earTraining).id(Page.ear)
                case .journal: PracticeJournalView()
                case .tools: InstrumentToolsView(controller: controller)
                }
            }
            .frame(minWidth: 640, minHeight: 560)
        }
        .tint(TunerTheme.accent)
        .sheet(isPresented: $showsSettings) { SettingsView(controller: controller) }
    }
    private func row(_ page: Page) -> some View {
        Label(ToolkitStrings.text(page.title), systemImage: page.symbol).padding(.vertical, 3).tag(page)
    }
}
#endif
