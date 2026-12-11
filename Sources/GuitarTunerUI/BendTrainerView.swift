import GuitarTunerKit
import SwiftUI

struct BendTrainerView: View {
    @State private var captureOwner = UUID()
    @Bindable var controller: TunerController
    private var session: BendSession { controller.bendSession }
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
        ZStack {
            TunerTheme.background
            #if os(macOS)
            macLayout
            #else
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Bend trainer").font(.title2.weight(.semibold))
                    Text("Hold a steady starting note, lock it, then bend and return.").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Button("Half step") { reset(100) }
                            Button("Whole step") { reset(200) }
                            Button("1½ steps") { reset(300) }
                        }.buttonStyle(ToolkitButtonStyle())
                        HStack {
                            Text("Target")
                            Slider(value: Binding(get: { session.targetCents }, set: { reset($0) }), in: 25...400, step: 25)
                            Text("+\(Int(session.targetCents))¢").monospacedDigit().frame(width: 65)
                        }
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Starting note → target").font(.caption).foregroundStyle(.secondary)
                                Text("\(baseName) → \(targetName)").font(.title2.weight(.semibold))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 5) {
                                Text("Target deviation").font(.caption).foregroundStyle(.secondary)
                                Text(session.currentCents.map { TunerFormat.cents($0 - session.targetCents) } ?? "—")
                                    .font(.title2.monospacedDigit())
                            }
                        }
                        HStack {
                            Button("Lock note") { controller.bendSession.lock(); controller.saveBendSession() }
                                .buttonStyle(ToolkitButtonStyle(prominent: true)).disabled(!session.canLock)
                            Button("New attempt") { reset(session.targetCents) }.buttonStyle(ToolkitButtonStyle())
                            Spacer()
                            Text(statusText).font(.caption).foregroundStyle(.secondary)
                        }
                        chart.frame(height: 220)
                        HStack(alignment: .top) {
                            metric("Target hold", String(format: "%.1f s", session.longestHold))
                            metric("Overshoot", session.peakCents.map { TunerFormat.cents(max(0, $0 - session.targetCents)) } ?? "—")
                            metric("Result", session.reachedTarget ? "Held" : "Not held")
                        }
                        Divider()
                        Text("Lock  →  Bend  →  Hold  →  Release")
                            .font(.subheadline.weight(.medium))
                        Text("Hold within ±10¢ for 0.5 s. Gaps indicate unreliable input. Peak covers the whole attempt.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.tunerCard()
                    if let message = controller.status.message { Text(message).foregroundStyle(TunerTheme.sharp) }
                    if !controller.isRunning { Button("Start listening") { Task { await controller.requestCapture(for: captureOwner) } }.buttonStyle(ToolkitButtonStyle(prominent: true)) }
                }.padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            #endif
        }
        .task { await controller.requestCapture(for: captureOwner) }
        .onDisappear {
            controller.saveBendSession()
            controller.releaseCapture(for: captureOwner)
        }
        .onChange(of: controller.reading) { _, reading in
            let valid = !reading.isHeld && reading.clarity >= 0.55 && reading.rms >= reading.gate
            let previous = session.phase
            controller.bendSession.ingest(frequency: valid ? reading.rawFrequency : nil, time: reading.timestamp)
            if previous != .completed && session.phase == .completed { controller.saveBendSession() }
        }
    }
    #if os(macOS)
    private var macLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Bend trainer").font(.title2.weight(.semibold))
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Target interval").tunerSectionTitle()
                    HStack {
                        Button("½ step") { reset(100) }
                        Button("Whole step") { reset(200) }
                        Button("1½ steps") { reset(300) }
                    }.buttonStyle(ToolkitButtonStyle())
                    HStack {
                        Slider(value: Binding(get: { session.targetCents }, set: { reset($0) }), in: 25...400, step: 25)
                        Text("+\(Int(session.targetCents))¢").monospacedDigit().frame(width: 60)
                    }
                    Divider()
                    Text("Starting note → target").font(.caption).foregroundStyle(.secondary)
                    Text("\(baseName) → \(targetName)").font(.title2.weight(.semibold))
                    HStack {
                        Button("Lock note") { controller.bendSession.lock(); controller.saveBendSession() }.buttonStyle(ToolkitButtonStyle(prominent: true)).disabled(!session.canLock)
                        Button("New attempt") { reset(session.targetCents) }.buttonStyle(ToolkitButtonStyle())
                    }
                    Text(statusText).font(.callout).foregroundStyle(.secondary)
                    Text("Hold within ±10¢ for 0.5 seconds, then release.").font(.caption).foregroundStyle(.secondary)
                    if let message = controller.status.message { Text(message).font(.caption).foregroundStyle(TunerTheme.sharp) }
                    if !controller.isRunning { Button("Start listening") { Task { await controller.requestCapture(for: captureOwner) } } }
                }.tunerCard().frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Target deviation").tunerSectionTitle()
                        Spacer()
                        Text(session.currentCents.map { TunerFormat.cents($0 - session.targetCents) } ?? "—").font(.title3.monospacedDigit())
                    }
                    chart.frame(height: 220)
                    HStack {
                        metric("Target hold", String(format: "%.1f s", session.longestHold))
                        metric("Overshoot", session.peakCents.map { TunerFormat.cents(max(0, $0 - session.targetCents)) } ?? "—")
                        metric("Result", session.reachedTarget ? "Held" : "Not held")
                    }
                    Text("Lock  →  Bend  →  Hold  →  Release").font(.caption.weight(.medium))
                    Text("Gaps indicate unreliable input. Peak covers the whole attempt.").font(.caption).foregroundStyle(.secondary)
                }.tunerCard().frame(maxWidth: .infinity)
            }.frame(maxHeight: .infinity, alignment: .top)
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    #endif

    private var statusText: String {
        switch session.phase {
        case .preparing: "Hold a steady note"
        case .ready: "Ready to lock"
        case .bending: "Bend toward target"
        case .holding: session.reachedTarget ? "Target held · release" : "Hold at target"
        case .releasing: "Return to starting pitch"
        case .completed: session.reachedTarget ? "Attempt complete" : "Completed without target hold"
        }
    }
    private func reset(_ target: Double) { controller.bendSession.reset(target: target); controller.saveBendSession() }
    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(title).font(.caption).foregroundStyle(.secondary); Text(value).font(.headline.monospacedDigit()) }.frame(maxWidth: .infinity, alignment: .leading)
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
                context.draw(Text("\(6 - second * 2)s ago").font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: x, y: size.height - 7), anchor: .center)
            }
            var path = Path(); var last: Double?
            for point in session.points where point.time >= start {
                let position = CGPoint(x: left + width * CGFloat((point.time - start) / 6), y: y(min(max(point.cents, 0), upper)))
                if let last, point.time - last < 0.2 { path.addLine(to: position) } else { path.move(to: position) }
                last = point.time
            }
            context.stroke(path, with: .color(TunerTheme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }.tunerInset().accessibilityLabel("Bend pitch history, last six seconds")
    }
}
