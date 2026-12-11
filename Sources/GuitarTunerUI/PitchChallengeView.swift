import Foundation
import GuitarTunerKit
import SwiftUI

struct PitchChallengeView: View {
    let controller: TunerController

    @Environment(\.scenePhase) private var scenePhase
    @State private var fixed = 0
    @State private var paused = false
    @State private var skipped = 0
    @State private var directions: [Bool] = []
    private let trialCount = 20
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
    @AppStorage("recordsPracticeJournal") private var recordsPractice = true

    var body: some View {
        ToolkitPage(title: "Pitch Challenge") {
            if let round {
                if answered == trialCount {
                    Text(ToolkitStrings.format("%@ / %@ correct · %@ skipped · %@ replays", correctByOffset.values.reduce(0, +).formatted(), (answered - skipped).formatted(), skipped.formatted(), replayCount.formatted()))
                        .font(.headline)
                    ForEach(PitchChallengeRound.offsets, id: \.self) { offset in
                        if let total = totalByOffset[offset] {
                            Text(ToolkitStrings.format("%@¢ · %@ / %@ correct", offset.formatted(), correctByOffset[offset, default: 0].formatted(), total.formatted()))
                        }
                    }
                    Button(ToolkitStrings.text("Play again")) { start() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                } else if paused {
                    Text(ToolkitStrings.text("Paused"))
                    Button(ToolkitStrings.text("Resume")) { paused = false }
                } else {
                    ToolkitSection {
                        HStack(spacing: 14) {
                            Image(systemName: "waveform").accessibilityHidden(true)
                            Text("A → B").font(.largeTitle.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(ToolkitStrings.text("Is B higher or lower?")).font(.headline)
                        Button(ToolkitStrings.text(plays == 0 ? "Play A → B" : "Replay A → B"), systemImage: "speaker.wave.2") {
                            play()
                        }
                        .buttonStyle(ToolkitButtonStyle(prominent: true))
                        .disabled(playback != nil)
                        if playback != nil { Text(ToolkitStrings.text("Listening…")) }
                    }
                    HStack {
                        Button { answer(higher: false) } label: {
                            Label(ToolkitStrings.text("Lower"), systemImage: "arrow.down").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        Button { answer(higher: true) } label: {
                            Label(ToolkitStrings.text("Higher"), systemImage: "arrow.up").frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                    .buttonStyle(ToolkitButtonStyle())
                    .disabled(!listened || playback != nil)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 54))]) {
                        ForEach(PitchChallengeRound.offsets, id: \.self) { offset in
                            Text(round.cents == offset ? "✓ \(offset)¢" : "\(offset)¢")
                                .padding(5)
                                .background(round.cents == offset ? TunerTheme.track : .clear)
                        }
                    }
                    Text(ToolkitStrings.format("Question %@ of %@", (answered + 1).formatted(), trialCount.formatted()))
                    HStack {
                        Button(ToolkitStrings.text("Pause")) { pause() }
                        Button(ToolkitStrings.text("Skip")) { finishTrial(skipping: true) }
                    }
                    if !feedback.isEmpty { Text(ToolkitStrings.text(feedback)) }
                    if let error { Text(ToolkitStrings.text(error)).foregroundStyle(.secondary) }
                }
                Button(ToolkitStrings.text("End round")) { reset() }
            } else {
                Text(ToolkitStrings.text("Pitch difference")).tunerSectionTitle()
                ToolkitChoiceGroup(title: "Pitch difference", selection: $fixed, values: [0] + PitchChallengeRound.offsets) {
                    Text($0 == 0 ? ToolkitStrings.text("Adaptive") : "\($0.formatted())¢")
                }
                Slider(value: $volume, in: 0...1) { Text(ToolkitStrings.text("Playback volume")) }
                Button(ToolkitStrings.text("Start")) { start() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                if let last = PracticeJournal.shared.games.first(where: { $0.game == .pitch }) {
                    Text(ToolkitStrings.format("Last round · %@ / %@ correct", last.correct.formatted(), (last.total - last.skipped).formatted())).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .onDisappear { reset() }
        .onChange(of: controller.isRunning) { _, isRunning in
            if isRunning, playback != nil {
                stopPlayback()
                error = "Listening started in another activity. Stop listening there before replaying."
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, round != nil, answered < trialCount { pause() }
        }
    }

    private func start() {
        reset()
        round = PitchChallengeRound(fixed: fixed == 0 ? nil : fixed)
        answered = 0
        skipped = 0
        directions = []
        replayCount = 0
        correctByOffset = [:]
        totalByOffset = [:]
        next()
    }

    private func pause() {
        stopPlayback()
        paused = true
    }

    private func stopPlayback() {
        playback?.cancel()
        playback = nil
        controller.stopLearningAudio(owner: owner)
        owner = UUID()
    }

    private func reset() {
        stopPlayback()
        paused = false
        feedback = ""
        error = nil
        round = nil
    }

    private func next() {
        guard let round else { return }
        let root = Double(Int.random(in: 48...66))
        if directions.isEmpty { directions = [true, true, true, false, false, false].shuffled() }
        let higher = directions.removeLast()
        pair = [root, root + Double(round.cents) / (higher ? 100 : -100)]
        listened = false
        plays = 0
        error = nil
    }

    private func play() {
        guard playback == nil else { return }
        guard !controller.isRunning, controller.status != .requestingPermission else {
            error = "Stop listening in the other activity before playing the pair."
            return
        }
        let token = owner
        let question = LearningQuestion.pitchPair(first: pair[0], second: pair[1])
        error = nil
        playback = Task {
            do {
                try await controller.playLearningAudio(question, volume: volume, owner: token)
                try await Task.sleep(for: .seconds(question.beatSeconds * 5))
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
        guard listened, playback == nil, let round, answered < trialCount else { return }
        let actual = pair[1] > pair[0]
        let correct = higher == actual
        switch (correct, actual) {
        case (true, true): feedback = "Correct · B was higher"
        case (true, false): feedback = "Correct · B was lower"
        case (false, true): feedback = "Incorrect · B was higher"
        case (false, false): feedback = "Incorrect · B was lower"
        }
        totalByOffset[round.cents, default: 0] += 1
        if correct { correctByOffset[round.cents, default: 0] += 1 }
        self.round?.record(correct: correct)
        finishTrial(skipping: false)
    }

    private func finishTrial(skipping: Bool) {
        guard !paused, answered < trialCount else { return }
        if skipping {
            stopPlayback()
            skipped += 1
            feedback = "Skipped"
        }
        answered += 1
        if answered == trialCount {
            if recordsPractice {
                var metrics = ["replays": replayCount]
                for (offset, total) in totalByOffset {
                    metrics["total_\(offset)c"] = total
                    metrics["correct_\(offset)c"] = correctByOffset[offset, default: 0]
                }
                PracticeJournal.shared.record(GameHistoryEntry(
                    game: .pitch, configuration: fixed == 0 ? "Adaptive" : "Fixed \(fixed)¢",
                    correct: correctByOffset.values.reduce(0, +), total: answered, skipped: skipped, metrics: metrics
                ))
            }
        } else {
            next()
        }
    }
}
