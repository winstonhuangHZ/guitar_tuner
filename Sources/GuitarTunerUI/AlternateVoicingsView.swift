import GuitarTunerKit
import SwiftUI

struct AlternateVoicingsView: View {
    let voicing: ChordVoicing
    @State private var alternatives: [ChordVoicing] = []
    @State private var selected = 0

    var body: some View {
        let shapes = [voicing] + alternatives
        VStack {
            ChordDiagramView(voicing: shapes[shapes.indices.contains(selected) ? selected : 0], revealsName: false).frame(height: 150)
            if shapes.count > 1 {
                Picker("Voicing", selection: $selected) {
                    ForEach(shapes.indices, id: \.self) { index in
                        Text(index == 0 ? "Question shape" : "Position \(shapes[index].baseFret) · Shape \(index + 1)").tag(index)
                    }
                }
            }
        }
        .task(id: voicing) {
            selected = 0
            alternatives = []
            let target = voicing
            let task = Task.detached {
                ChordVoicingSearch.find(root: target.root, quality: target.quality, tuning: target.tuning, limit: 12)
                    .filter { $0.frets != target.frets && $0.pitchClasses == target.chordPitchClasses }
            }
            let matches = await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            guard !Task.isCancelled else { return }
            alternatives = matches
        }
    }
}
