import GuitarTunerKit
import SwiftUI

struct ChordToolsView: View {
    @Bindable var controller: TunerController
    @State private var reverse = false

    var body: some View {
        VStack(spacing: 0) {
            ToolkitChoiceGroup(title: "Chord tool", selection: $reverse, values: [false, true]) { Text($0 ? "Find chord" : "Practice") }
            .frame(maxWidth: 360)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            if reverse {
                ReverseChordView(controller: controller)
            } else {
                ChordPracticeView(controller: controller)
            }
        }
        .background(TunerTheme.canvas)
    }
}
