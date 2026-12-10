import GuitarTunerKit
import SwiftUI

struct PracticeToolsView: View {
    @Bindable var controller: TunerController
    @State private var bend = false
    var body: some View {
        VStack(spacing: 0) {
            Picker("Practice tool", selection: $bend) {
                Text("Progressions").tag(false)
                Text("Bend trainer").tag(true)
            }.pickerStyle(.segmented).frame(maxWidth: 360).padding(8)
            if bend { BendTrainerView(controller: controller) }
            else { PracticeProgressView(controller: controller) }
        }.background(TunerTheme.canvas)
    }
}
