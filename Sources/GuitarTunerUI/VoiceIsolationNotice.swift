import GuitarTunerKit
import SwiftUI

struct VoiceIsolationNotice: View {
    let controller: TunerController

    var body: some View {
        if controller.isVoiceIsolationActive {
            VStack(alignment: .leading, spacing: 8) {
                Label(ToolkitStrings.text("Voice Isolation is on. Switch the microphone to Standard to hear the guitar."),
                      systemImage: "mic.badge.xmark")
                    .fixedSize(horizontal: false, vertical: true)
                Button(ToolkitStrings.text("Microphone modes")) { controller.openMicrophoneModes() }
                    .buttonStyle(ToolkitButtonStyle())
            }
            .tunerCard()
        }
    }
}
