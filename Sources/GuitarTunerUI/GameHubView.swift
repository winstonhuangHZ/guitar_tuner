import GuitarTunerKit
import SwiftUI

struct GameHubView: View {
    let controller: TunerController
    @State private var activity: Activity?

    private enum Activity: String, Identifiable {
        case quickTimeAttack = "Quick Play"
        case timeAttack = "Chord Time Attack"
        case hunt = "Fretboard Hunt"
        case pitch = "Pitch Challenge"
        case learning = "Chord Practice"
        case ear = "Ear Training"

        var id: Self { self }
    }

    var body: some View {
        ToolkitPage(title: "Games") {
            card(.quickTimeAttack, symbol: "play.fill", description: "Start Time Attack with your saved setup.")
            Text(ToolkitStrings.text("Games")).tunerSectionTitle()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], alignment: .leading, spacing: 10) {
                card(.timeAttack, symbol: "timer", description: "Name chord shapes against the clock.")
                card(.hunt, symbol: "scope", description: "Find notes on the fretboard.")
                card(.pitch, symbol: "waveform", description: "Listen and choose higher or lower.")
            }
            Text(ToolkitStrings.text("Practice")).tunerSectionTitle()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], alignment: .leading, spacing: 10) {
                card(.learning, symbol: "guitars", description: "Practise chord shapes, memory, playing and switching.")
                card(.ear, symbol: "ear", description: "Train intervals, harmony, scales, rhythm and pitch.")
            }
        }
        .sheet(item: $activity) { activity in
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(ToolkitStrings.text("Done")) { self.activity = nil }.buttonStyle(ToolkitButtonStyle())
                }
                .padding()
                switch activity {
                case .quickTimeAttack: ChordTimeAttackView(controller: controller, quickPlay: true)
                case .timeAttack: ChordTimeAttackView(controller: controller)
                case .hunt: FretboardHuntView(controller: controller)
                case .pitch: PitchChallengeView(controller: controller)
                case .learning: LearningView(controller: controller, modes: LearningMode.games)
                case .ear: LearningView(controller: controller, modes: LearningMode.earTraining)
                }
            }
            #if os(macOS)
            .frame(minWidth: 570, minHeight: 530)
            #endif
        }
    }

    private func card(_ activity: Activity, symbol: String, description: String) -> some View {
        Button {
            self.activity = activity
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label(ToolkitStrings.text(activity.rawValue), systemImage: symbol).font(.headline)
                    Text(ToolkitStrings.text(description)).font(.caption)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(.vertical, 10)
        }
        .buttonStyle(ToolkitButtonStyle(prominent: activity == .quickTimeAttack))
    }
}
