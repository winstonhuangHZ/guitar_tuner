import AppKit
import SwiftUI
import GuitarTunerKit
import GuitarTunerUI

@MainActor final class Model: ObservableObject {
    @Published var reading = TunerReading.idle
    let controller = TunerController()
    var ticks = [Double]()
    var last = ProcessInfo.processInfo.systemUptime
    var start = ProcessInfo.processInfo.systemUptime
    var frameTimer: Timer?
    var pitchTimer: Timer?
    func run() {
        frameTimer = Timer.scheduledTimer(withTimeInterval: 1.0/60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                self.ticks.append((now-self.last)*1000); self.last = now
                if now-self.start > 8 {
                    let a = self.ticks.sorted(); let p = a[Int(Double(a.count-1)*0.95)]
                    print("ticks=\(a.count) p95_ms=\(p) max_ms=\(a.last!)", terminator:"\n"); fflush(stdout); NSApplication.shared.terminate(nil)
                }
            }
        }
        pitchTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = ProcessInfo.processInfo.systemUptime-self.start
                let cents = sin(t*4)*40
                self.reading = TunerReading(frequency: 82.4 * pow(2,cents/1200), clarity: 0.9, level: 0.5, rms: 0.1, gate: 0.01, cents: cents, isInTune: abs(cents)<5, timestamp:t)
            }
        }
    }
}
struct TestView: View {
    @ObservedObject var model: Model
    let flags = Set(ProcessInfo.processInfo.environment["ABLATION",default:"gauge,selector,controls,geometry,animation"].split(separator:",").map(String.init))
    var body: some View {
        let content = HStack(alignment:.top) {
            VStack {
                if flags.contains("gauge") { TunerGaugeView(reading:model.reading).frame(width:310,height:310).transaction { if !flags.contains("animation") { $0.animation = nil; $0.disablesAnimations = true } } }
                if flags.contains("selector") { StringPickerView(preset:.standardGuitar,selection:.automatic,referencePitch:440,detectedStringID:nil,onSelect:{_ in}) }
            }.frame(width:380)
            if flags.contains("controls") { TunerControlsView(controller:model.controller).frame(width:290) }
        }
        Group {
            if flags.contains("fit") {
                ViewThatFits(in: .horizontal) { content; content }
            } else if flags.contains("geometry") {
                GeometryReader { _ in content }
            } else {
                content
            }
        }.frame(width:800,height:650)
    }
}
MainActor.assumeIsolated {
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let model = Model()
let window = NSWindow(contentRect:NSRect(x:0,y:0,width:800,height:650),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
window.contentView = NSHostingView(rootView: TestView(model:model))
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps:true)
model.run()
app.run()
}
