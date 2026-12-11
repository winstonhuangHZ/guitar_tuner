import GuitarTunerKit
import SwiftUI

struct PracticeToolsView: View {
    @Bindable var controller: TunerController

    var body: some View {
        NavigationStack {
            ToolkitPage(title: "Practice") {
                ToolkitSection(title: "Play and listen") {
                    link("Games", symbol: "gamecontroller") {
                        GameHubView(controller: controller)
                    }
                    link("Ear Training", symbol: "ear") {
                        LearningView(controller: controller, modes: LearningMode.earTraining)
                    }
                    link("Progressions", symbol: "music.note.list") { PracticeProgressView(controller: controller) }
                    link("Bend Trainer", symbol: "chart.line.uptrend.xyaxis") { BendTrainerView(controller: controller) }
                }
                ToolkitSection(title: "Tools and history") {
                    link("Instrument Tools", symbol: "wrench.and.screwdriver") { InstrumentToolsView(controller: controller) }
                    link("Practice Journal", symbol: "book.closed") { PracticeJournalView() }
                }
            }
        }
    }

    private func link<Destination: View>(
        _ title: LocalizedStringKey, symbol: String, @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                Image(systemName: symbol)
                    .frame(width: 30, height: 30)
                    .background(TunerTheme.track, in: RoundedRectangle(cornerRadius: 7))
                Text(title, bundle: ToolkitStrings.bundle)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(ToolkitButtonStyle())
    }
}
