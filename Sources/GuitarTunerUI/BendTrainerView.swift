import GuitarTunerKit
import SwiftUI

struct BendTrainerView: View {
    @Bindable var controller: TunerController
    @State private var targetCents = 200.0
    @State private var baseFrequency: Double?
    @State private var baseNote: Note?
    @State private var samples: [(time: TimeInterval, cents: Double)] = []
    @State private var currentCents: Double?
    private var liveFrequency: Double? {
        let reading = controller.reading
        guard !reading.isHeld, reading.clarity >= 0.55, reading.rms >= reading.gate,
              let frequency = reading.rawFrequency, frequency.isFinite, frequency > 0 else { return nil }
        return frequency
    }
    var body: some View {
        ZStack {
            TunerTheme.background
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Bend trainer").font(.title2.weight(.semibold))
                    Text("Play and hold the starting note, lock it, then bend toward the target.")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Preset").foregroundStyle(.secondary)
                            Button("Half step") { targetCents = 100 }
                            Button("Whole step") { targetCents = 200 }
                            Button("1½ steps") { targetCents = 300 }
                        }.buttonStyle(.bordered)
                        HStack {
                            Text("Target")
                            Slider(value: $targetCents, in: 25...400, step: 25)
                            Text("+\(Int(targetCents))¢").monospacedDigit().frame(width: 65)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(baseNote.map { "Starting note: \($0.description())" } ?? "Starting note not locked")
                                    .font(.headline)
                                Text(baseFrequency.map { TunerFormat.frequency($0) } ?? "Play one note")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(baseFrequency == nil ? "Lock note" : "Lock again") { lockNote() }
                                .buttonStyle(.borderedProminent).disabled(liveFrequency == nil)
                        }
                        if let currentCents {
                            Text("Target error: \(TunerFormat.cents(currentCents - targetCents))")
                                .font(.headline.monospacedDigit())
                        } else {
                            Text(baseFrequency == nil ? "Waiting for a clear note" : "Play the locked note and bend")
                                .foregroundStyle(.secondary)
                        }
                        if let currentCents {
                            Text(abs(currentCents - targetCents) <= 10 ? "Within 10¢ of target" : (currentCents < targetCents ? "Bend higher" : "Ease back"))
                                .font(.subheadline).foregroundStyle(abs(currentCents - targetCents) <= 10 ? TunerTheme.inTune : .secondary)
                        }
                        if let peak = samples.map(\.cents).max() {
                            Text("Peak: \(TunerFormat.cents(peak)) · overshoot: \(TunerFormat.cents(max(0, peak - targetCents)))")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        chart.frame(height: 180)
                        Text("Last 6 seconds · gap means no reliable signal. Pitch is measured relative to the locked frequency.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.tunerCard()
                    if let message = controller.status.message { Text(message).foregroundStyle(TunerTheme.sharp) }
                    if !controller.isRunning { Button("Start listening") { Task { await controller.start() } }.buttonStyle(.borderedProminent) }
                }.padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
        }
        .task { await controller.start() }
        .onChange(of: controller.reading) { _, reading in update(reading) }
        .onChange(of: targetCents) { _, _ in samples = []; currentCents = nil }
    }
    private func lockNote() {
        guard let frequency = liveFrequency else { return }
        baseFrequency = frequency
        baseNote = NoteMath.nearestNote(forFrequency: frequency, referencePitch: controller.referencePitch)?.note
        samples = []
        currentCents = nil
    }
    private func update(_ reading: TunerReading) {
        guard let baseFrequency else { return }
        guard let frequency = liveFrequency else { currentCents = nil; return }
        let cents = NoteMath.cents(from: frequency, to: baseFrequency)
        guard cents.isFinite, abs(cents) < 1200 else { currentCents = nil; return }
        currentCents = cents
        samples.append((reading.timestamp, cents))
        samples.removeAll { reading.timestamp - $0.time > 6 }
    }
    private var chart: some View {
        Canvas { context, size in
            let lower = -50.0, upper = max(targetCents + 100, 300)
            func y(_ cents: Double) -> CGFloat { size.height - CGFloat((cents - lower) / (upper - lower)) * size.height }
            let band = CGRect(x: 0, y: y(targetCents + 10), width: size.width, height: y(targetCents - 10) - y(targetCents + 10))
            context.fill(Path(band), with: .color(TunerTheme.inTune.opacity(0.12)))
            for value in [0.0, targetCents] {
                var line = Path(); line.move(to: CGPoint(x: 0, y: y(value))); line.addLine(to: CGPoint(x: size.width, y: y(value)))
                context.stroke(line, with: .color(value == 0 ? TunerTheme.hairline : TunerTheme.inTune.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            guard !samples.isEmpty else { return }
            let end = max(controller.reading.timestamp, samples.last?.time ?? 0)
            var path = Path()
            var last: TimeInterval?
            for sample in samples {
                let point = CGPoint(x: size.width * CGFloat((sample.time - (end - 6)) / 6), y: y(min(max(sample.cents, lower), upper)))
                if let last, sample.time - last < 0.2 { path.addLine(to: point) } else { path.move(to: point) }
                last = sample.time
            }
            context.stroke(path, with: .color(TunerTheme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }.tunerInset()
        .accessibilityLabel("Bend pitch history, target \(Int(targetCents)) cents")
    }
}
