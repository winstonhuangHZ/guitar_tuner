import GuitarTunerKit
import SwiftUI

struct BendTrainerView: View {
    @State private var captureOwner = UUID()
    @Bindable var controller: TunerController
    private var trainer: BendTrainer { controller.bendTrainer }
    private var session: BendSession { trainer.display }
    private var baseName: String {
        guard let frequency = session.baseFrequency,
              let note = NoteMath.nearestNote(forFrequency: frequency, referencePitch: controller.referencePitch)?.note else { return "—" }
        return note.description()
    }
    private var targetName: String {
        guard let base = session.baseFrequency, session.targetCents.truncatingRemainder(dividingBy: 100) == 0,
              let note = NoteMath.nearestNote(forFrequency: base * pow(2, session.targetCents / 1200), referencePitch: controller.referencePitch)?.note else { return "+\(Int(session.targetCents))¢" }
        return note.description()
    }
    var body: some View {
        ToolkitPage(title: "Bend Trainer") {
            Text(ToolkitStrings.text("Pluck and hold an unbent note. When it locks, bend to the target, hold, return to pitch, then mute."))
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    controls.frame(minWidth: 245, maxWidth: 285)
                    feedback.frame(minWidth: 360, maxWidth: .infinity)
                }
                VStack(spacing: 16) {
                    controls
                    feedback
                }
            }
        }
        .task {
            controller.resetBendTrainer()
            await controller.requestCapture(for: captureOwner)
        }
        .onDisappear { controller.releaseCapture(for: captureOwner) }
        .onChange(of: controller.reading) { _, reading in
            controller.consumeBendReading(reading, owner: captureOwner)
        }
    }

    private var controls: some View {
        ToolkitSection(title: "Target interval") {
            ToolkitChoiceGroup(title: "Target interval", selection: target, values: [100.0, 200, 300]) { cents in
                switch cents {
                case 100: Text(ToolkitStrings.text("½ step"))
                case 200: Text(ToolkitStrings.text("Whole step"))
                default: Text(ToolkitStrings.text("1½ steps"))
                }
            }
            HStack {
                Slider(value: target, in: 25...400, step: 25)
                    .accessibilityLabel(ToolkitStrings.text("Target cents"))
                Text("+\(Int(trainer.targetCents))¢").monospacedDigit()
            }
            Label(ToolkitStrings.text(statusText), systemImage: statusIcon)
                .font(.headline)
                .accessibilityAddTraits(.updatesFrequently)
            if let message = controller.status.message { Text(ToolkitStrings.text(message)).foregroundStyle(.secondary) }
            if !controller.isRunning {
                Button(ToolkitStrings.text("Start listening")) {
                    Task { await controller.requestCapture(for: captureOwner) }
                }.buttonStyle(ToolkitButtonStyle(prominent: true))
            }
            Button(ToolkitStrings.text("Reset attempt")) { controller.resetBendTrainer() }
                .buttonStyle(ToolkitButtonStyle())
                .disabled(trainer.state == .waitingForMute || trainer.state == .armed)
        }
    }

    private var feedback: some View {
        let title: LocalizedStringKey = trainer.state == .measuring ? "Live bend"
            : trainer.lastResult == nil ? "Bend feedback" : "Last attempt"
        return ToolkitSection(title: title) {
            HStack {
                metric("Starting note → target", "\(baseName) → \(targetName)")
                metric("Target deviation", session.currentCents.map { TunerFormat.cents($0 - session.targetCents) } ?? "—")
            }
            chart.frame(height: 220)
            HStack(alignment: .top) {
                metric("Target hold", ToolkitStrings.format("%.1f s", session.longestHold))
                metric("Overshoot", session.peakCents.map { TunerFormat.cents(max(0, $0 - session.targetCents)) } ?? "—")
                metric("Result", session.phase == .completed ? (session.reachedTarget ? ToolkitStrings.text("Held") : ToolkitStrings.text("Not held")) : "—")
            }
            Text(ToolkitStrings.text("Hold within ±10¢ for 0.5 seconds. Gaps in the chart mark unreliable input."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var target: Binding<Double> {
        Binding(get: { trainer.targetCents }, set: { controller.resetBendTrainer(target: $0) })
    }

    private var statusIcon: String {
        switch trainer.state {
        case .waitingForMute: "speaker.slash"
        case .armed, .acquiring: "waveform"
        case .measuring: "lock.fill"
        case .complete: "checkmark.circle"
        }
    }

    private var statusText: String {
        switch trainer.state {
        case .waitingForMute: "Mute the strings to arm"
        case .armed: "Play the unbent note"
        case .acquiring: "Hold the unbent note steady"
        case .complete: "Attempt complete · mute to repeat"
        case .measuring:
            switch session.phase {
            case .holding: session.reachedTarget ? "Target held · return to pitch" : "Hold at target"
            case .releasing: "Keep the note at its starting pitch"
            default: "Starting note locked · bend toward target"
            }
        }
    }
    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(ToolkitStrings.text(title)).font(.caption).foregroundStyle(.secondary); Text(value).font(.headline.monospacedDigit()) }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var chart: some View {
        Canvas { context, size in
            let left: CGFloat = 45, bottom: CGFloat = 24
            let width = max(size.width - left - 8, 1), height = max(size.height - bottom - 8, 1)
            let upper = max(session.targetCents + 100, 300)
            func y(_ cents: Double) -> CGFloat { 8 + height * (1 - CGFloat(cents / upper)) }
            let band = CGRect(x: left, y: y(session.targetCents + 10), width: width, height: y(session.targetCents - 10) - y(session.targetCents + 10))
            context.fill(Path(band), with: .color(TunerTheme.inTune.opacity(0.12)))
            for value in stride(from: 0.0, through: upper, by: 100) {
                var line = Path(); line.move(to: CGPoint(x: left, y: y(value))); line.addLine(to: CGPoint(x: left + width, y: y(value)))
                context.stroke(line, with: .color(TunerTheme.hairline), lineWidth: 1)
                context.draw(Text("\(Int(value))¢").font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: left - 5, y: y(value)), anchor: .trailing)
            }
            let end = session.phase == .completed ? (session.points.last?.time ?? 0) : max(session.points.last?.time ?? 0, controller.reading.timestamp)
            let start = end - 6
            for second in 0...3 {
                let x = left + width * CGFloat(second) / 3
                context.draw(Text(ToolkitStrings.format("%@ s ago", (6 - second * 2).formatted())).font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: x, y: size.height - 7), anchor: .center)
            }
            var path = Path(); var last: Double?
            for point in session.points where point.time >= start {
                let position = CGPoint(x: left + width * CGFloat((point.time - start) / 6), y: y(min(max(point.cents, 0), upper)))
                if let last, point.time - last < 0.2 { path.addLine(to: position) } else { path.move(to: position) }
                last = point.time
            }
            context.stroke(path, with: .color(TunerTheme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }.tunerInset().accessibilityLabel(ToolkitStrings.text("Bend pitch history, last six seconds"))
    }
}
