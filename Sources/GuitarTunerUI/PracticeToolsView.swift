import GuitarTunerKit
import SwiftUI

struct PracticeToolsView: View {
    @Bindable var controller: TunerController

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Games") { LearningView(controller: controller, modes: LearningMode.games) }
                NavigationLink("Ear Training") { LearningView(controller: controller, modes: LearningMode.earTraining) }
                NavigationLink("Progressions") { PracticeProgressView(controller: controller) }
                NavigationLink("Bend Trainer") { BendTrainerView(controller: controller) }
                NavigationLink("Instrument Tools") { InstrumentToolsView(controller: controller) }
                NavigationLink("Practice Journal") { PracticeJournalView() }
            }
            .navigationTitle("Practice")
        }
    }
}
