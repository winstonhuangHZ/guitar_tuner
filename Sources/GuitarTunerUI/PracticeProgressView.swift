import GuitarTunerKit
import SwiftUI

/// Progress page: the progression trainer and what the tuning history says about each
/// string.
public struct PracticeProgressView: View {
    @State private var captureOwner = UUID()
    @Bindable public var controller: TunerController
    @State private var showsBuilder = false
    @State private var showsHistory = false

    public init(controller: TunerController) {
        self.controller = controller
    }

    public var body: some View {
        ZStack {
            TunerTheme.background
            #if os(macOS)
            VStack(spacing: 16) {
                header
                HStack(alignment: .top, spacing: 16) {
                    progressionCard.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 12) {
                        ToolkitChoiceGroup(title: "Details", selection: $showsHistory, values: [false, true]) { Text($0 ? "Tuning history" : "This run") }
                        if showsHistory { ScrollView { historyCard } } else { scoreCard }
                    }.frame(maxWidth: .infinity)
                }.frame(maxHeight: .infinity, alignment: .top)
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            #else
            ScrollView {
                VStack(spacing: 16) {
                    header
                    progressionCard
                    scoreCard
                    historyCard
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            #endif
        }
        .sheet(isPresented: $showsBuilder) { ProgressionBuilderView(controller: controller) }
        .task {
            await controller.requestCapture(for: captureOwner, workload: .chord)
            controller.refreshHistorySummary()
        }
        .onDisappear {
            controller.stopPracticeReference(owner: captureOwner)
            if controller.isProgressionRunning {
                controller.stopProgression()
                controller.stopMetronome()
            }
            controller.releaseCapture(for: captureOwner)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Practice")
                    .toolkitPageTitle()
                Text("Chord changes with the metronome, plus how your guitar drifts")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                controller.isProgressionRunning ? controller.stopProgression() : controller.startProgression()
            } label: {
                Label(
                    controller.isProgressionRunning ? "Stop" : "Start",
                    systemImage: controller.isProgressionRunning ? "stop.fill" : "play.fill"
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(controller.isProgressionRunning ? TunerTheme.surface : TunerTheme.accent)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            controller.isProgressionRunning ? TunerTheme.hairline : .clear,
                            lineWidth: 1
                        )
                )
                .foregroundStyle(controller.isProgressionRunning ? Color.primary : TunerTheme.onAccent)
            }
            .buttonStyle(.plain)
            .disabled(controller.customProgressionError != nil)
        }
    }

    private var progressionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Progression").tunerSectionTitle()
                Spacer()
                Text("\(controller.metronomeTempo.rounded(), specifier: "%.0f") BPM · \(controller.metronomePattern.timeSignature)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Picker(
                "Progression",
                selection: Binding(
                    get: { controller.progression.templateID },
                    set: { id in
                        if let template = ProgressionTemplate.template(id: id) {
                            // A new progression brings its own idiomatic key (minor
                            // templates start on the relative minor).
                            let key = template.prefersMinorKey
                                ? ProgressionKey(tonic: .a, isMinor: true)
                                : controller.progressionKey
                            controller.setProgression(template.resolve(in: key))
                        }
                    }
                )
            ) {
                if let custom = controller.customProgression {
                    Text(custom.name).tag(custom.id.uuidString)
                }
                ForEach(ProgressionTemplate.all) { template in
                    Text("\(template.name) — \(template.detail)").tag(template.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()

            if controller.customProgression == nil { keyPicker }
            else { Text(controller.progression.name).font(.headline) }
            Button("Build a progression") { showsBuilder = true }
            if let error = controller.customProgressionError {
                Text(error).foregroundStyle(.secondary)
            }

            // Chord chips with the result of the last run.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(controller.progression.steps.enumerated()), id: \.offset) { index, step in
                        let name = step.voicing.name
                        let score = controller.progressionScores.first { $0.id == index }
                        let isCurrent = controller.isProgressionRunning
                            && controller.progressionUpdate?.stepIndex == index
                        Text(name)
                            .font(.system(.headline, design: .rounded))
                            .padding(.vertical, 7)
                            .padding(.horizontal, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(background(for: score, isCurrent: isCurrent))
                            )
                            .foregroundStyle(foreground(for: score, isCurrent: isCurrent))
                    }
                }
                .padding(.vertical, 2)
            }

            if controller.progressionIsFinished {
                Text(finishedSummary)
                    .font(.callout)
                    .foregroundStyle(controller.progressionAccuracy == 1 ? TunerTheme.inTune : Color.primary)
            } else if controller.isProgressionRunning {
                Text(nextChordHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Start, and the metronome counts while the tuner scores every chord change.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .tunerCard()
    }

    private var nextChordHint: String {
        guard let voicing = controller.progressionCurrentVoicing else { return "" }
        return "Now: \(voicing.name) — \(voicing.quality.displayName)"
    }

    /// Key selector: the same roman numerals in any of the twelve keys, major or minor.
    private var keyPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Key").tunerSectionTitle()
                Spacer()
                Text(controller.progression.steps.map(\.degree).joined(separator: " – "))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ProgressionKey.all) { key in
                        Button {
                            controller.setProgressionKey(key)
                        } label: {
                            Text(key.isMinor ? "\(key.tonic.sharpName)m" : key.tonic.sharpName)
                                .font(.system(.subheadline, design: .rounded).weight(.medium))
                                .frame(minWidth: 34)
                                .padding(.vertical, 7)
                                .padding(.horizontal, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(key == controller.progressionKey ? TunerTheme.accent : TunerTheme.subtleFill)
                                )
                                .foregroundStyle(key == controller.progressionKey ? TunerTheme.onAccent : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func background(for score: ProgressionTrainer.StepScore?, isCurrent: Bool) -> Color {
        if let score {
            switch score.outcome {
            case .correct: return TunerTheme.inTune
            case .wrongChord: return TunerTheme.sharp
            case .uncertain: return TunerTheme.flat
            case .noSignal: return TunerTheme.idle
            }
        }
        return isCurrent ? TunerTheme.accent : TunerTheme.subtleFill
    }

    private func foreground(for score: ProgressionTrainer.StepScore?, isCurrent: Bool) -> Color {
        if score?.outcome == .noSignal {
            return Color.primary
        }
        return score != nil || isCurrent ? TunerTheme.onAccent : Color.primary
    }

    private var finishedSummary: String {
        let landed = controller.progressionScores.filter(\.isCorrect).count
        let total = controller.progressionScores.count
        var parts = ["Finished — \(landed)/\(total) changes landed"]
        if controller.progressionWrongChordCount > 0 {
            parts.append("\(controller.progressionWrongChordCount) different")
        }
        if controller.progressionUncertainCount > 0 {
            parts.append("\(controller.progressionUncertainCount) unclear")
        }
        if controller.progressionNoSignalCount > 0 {
            parts.append("\(controller.progressionNoSignalCount) not heard")
        }
        return parts.joined(separator: " · ")
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This run").tunerSectionTitle()
            HStack(spacing: 18) {
                metric("Accuracy", String(format: "%.0f%%", controller.progressionAccuracy * 100))
                metric("Chords", "\(controller.progressionScores.filter(\.isCorrect).count)/\(controller.progressionScores.count)")
                metric("Best streak", "\(controller.progressionBestStreak)")
            }
            HStack {
                Button("Reset run") { controller.resetProgression() }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Button("Hear it") { controller.playProgressionReference(owner: captureOwner) }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Spacer()
            }
        }
        .tunerCard()
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tuning history").tunerSectionTitle()
                Spacer()
                Text(summaryCaption)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if controller.tuningHistorySummary.isEmpty {
                Text("Nothing recorded yet. Tune a few strings and this fills in.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(controller.tuningHistorySummary.stats) { stat in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(stat.label).font(.callout)
                            Spacer()
                            Text(String(format: "%+.1f ¢", stat.averageCents))
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(abs(stat.averageCents) <= 5 ? TunerTheme.inTune : TunerTheme.sharp)
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(TunerTheme.track)
                                Capsule()
                                    .fill(abs(stat.averageCents) <= 5 ? TunerTheme.inTune : TunerTheme.sharp)
                                    .frame(width: proxy.size.width * min(abs(stat.averageCents) / 25, 1))
                            }
                        }
                        .frame(height: 6)
                        Text("\(stat.sampleCount) samples · in tune \(Int((stat.inTuneRatio * 100).rounded()))%")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 2)
                }

                if !controller.tuningHistorySummary.hints.isEmpty {
                    Divider().opacity(0.35)
                    ForEach(controller.tuningHistorySummary.hints, id: \.self) { hint in
                        Label(hint, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tunerCard()
    }

    private var summaryCaption: String {
        let summary = controller.tuningHistorySummary
        guard let last = summary.lastSample else { return "no samples" }
        let date = Date(timeIntervalSince1970: last)
        return "last \(date.formatted(date: .abbreviated, time: .shortened))"
    }
}
