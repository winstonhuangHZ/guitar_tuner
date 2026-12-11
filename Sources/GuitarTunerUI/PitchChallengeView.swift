import Foundation
import GuitarTunerKit
import SwiftUI

struct PitchChallengeView: View {
    let controller: TunerController

    @State private var fixed = 0
    @State private var volume = 0.65
    @State private var owner = UUID()
    @State private var round: PitchChallengeRound?
    @State private var pair: [Double] = []
    @State private var feedback = ""
    @State private var error: String?
    @State private var listened = false
    @State private var replayCount = 0
    @State private var plays = 0
    @State private var answered = 0
    @State private var correctByOffset: [Int: Int] = [:]
    @State private var totalByOffset: [Int: Int] = [:]
    @State private var playback: Task<Void, Never>?
    @AppStorage("pitchChallenge.lastResult") private var lastResult = ""

    var body: some View {
        ToolkitPage(title: "Pitch Challenge") {
            if let round {
                if answered == 10 {
                    Text("\(correctByOffset.values.reduce(0, +)) / 10 correct · \(replayCount) replays")
                        .font(.headline)
                    ForEach(PitchChallengeRound.offsets, id: \.self) { offset in
                        if let total = totalByOffset[offset] {
                            Text("\(offset)¢ · \(correctByOffset[offset, default: 0]) / \(total) correct")
                        }
                    }
                    Button("Play again") { start() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                } else {
                    ToolkitSection {
                        Text("A → B").font(.largeTitle)
                        Text("Is B higher or lower?").font(.headline)
                        Button(plays == 0 ? "Play A → B" : "Replay A → B", systemImage: "speaker.wave.2") {
                            play()
                        }
                        .disabled(playback != nil)
                        if playback != nil { Text("Listening…") }
                    }
                    HStack {
                        Button("↓ Lower") { answer(higher: false) }
                        Button("↑ Higher") { answer(higher: true) }
                    }
                    .buttonStyle(ToolkitButtonStyle())
                    .disabled(!listened || playback != nil)
                    HStack {
                        ForEach(PitchChallengeRound.offsets, id: \.self) { offset in
                            Text(round.cents == offset ? "✓ \(offset)¢" : "\(offset)¢")
                                .padding(5)
                                .background(round.cents == offset ? TunerTheme.track : .clear)
                        }
                    }
                    Text("Question \(answered + 1) of 10")
                    if !feedback.isEmpty { Text(feedback) }
                    if let error { Text(error).foregroundStyle(.secondary) }
                }
                Button("End round") { reset() }
            } else {
                Picker("Difficulty", selection: $fixed) {
                    Text("Adaptive").tag(0)
                    ForEach(PitchChallengeRound.offsets, id: \.self) { Text("\($0)¢").tag($0) }
                }
                Slider(value: $volume, in: 0...1) { Text("Playback volume") }
                Button("Start") { start() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                if !lastResult.isEmpty { Text(lastResult).foregroundStyle(.secondary) }
            }
        }
        .onDisappear { reset() }
    }

    private func start() {
        reset()
        round = PitchChallengeRound(fixed: fixed == 0 ? nil : fixed)
        answered = 0
        replayCount = 0
        correctByOffset = [:]
        totalByOffset = [:]
        next()
    }

    private func reset() {
        playback?.cancel()
        playback = nil
        controller.stopLearningAudio(owner: owner)
        owner = UUID()
        feedback = ""
        error = nil
        round = nil
    }

    private func next() {
        guard let round else { return }
        let root = Double(Int.random(in: 55...69))
        pair = [root, root + Double(round.cents) / (Bool.random() ? 100 : -100)]
        listened = false
        plays = 0
        error = nil
    }

    private func play() {
        guard playback == nil else { return }
        let token = owner
        let question = LearningQuestion.pitchPair(pair)
        error = nil
        playback = Task {
            do {
                try await controller.playLearningAudio(question, volume: volume, owner: token)
                try await Task.sleep(for: .seconds(question.beatSeconds * 2))
                guard !Task.isCancelled, owner == token else { return }
                controller.stopLearningAudio(owner: token)
                if plays > 0 { replayCount += 1 }
                plays += 1
                listened = true
            } catch {
                guard !Task.isCancelled, owner == token else { return }
                self.error = error.localizedDescription
            }
            playback = nil
        }
    }

    private func answer(higher: Bool) {
        guard listened, playback == nil, let round, answered < 10 else { return }
        let actual = pair[1] > pair[0]
        let correct = higher == actual
        feedback = "\(correct ? "Correct" : "Incorrect") · B was \(actual ? "higher" : "lower")"
        totalByOffset[round.cents, default: 0] += 1
        if correct { correctByOffset[round.cents, default: 0] += 1 }
        self.round?.record(correct: correct)
        answered += 1
        if answered == 10 {
            lastResult = "Last round · \(correctByOffset.values.reduce(0, +)) / 10 correct"
        } else {
            next()
        }
    }
}
