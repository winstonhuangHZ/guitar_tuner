#if os(macOS)
import AppKit
import GuitarTunerKit
import GuitarTunerUI
import SwiftUI

struct CompactTunerView: View {
    @Bindable var controller: TunerController
    let needsStartButton: Bool
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var owner = UUID()
    @State private var listening = false
    @AppStorage("showsMenuBarPitch") private var showsMenuBarPitch = false
    @AppStorage("pinsMiniTuner") private var pinsMiniTuner = false
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    private var quick: QuickSelections { .shared }

    private var strings: [InstrumentString] {
        let values = controller.preset.strings(capoFret: controller.capoFret)
        return leftHanded ? Array(values.reversed()) : values
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(ToolkitStrings.text(needsStartButton ? "Tuner" : "Mini Tuner"), systemImage: "tuningfork")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if controller.capoFret > 0 {
                    Text(ToolkitStrings.format("Capo %@", controller.capoFret.formatted())).font(.caption).foregroundStyle(.secondary)
                }
            }
            Menu {
                Picker(ToolkitStrings.text("Tuning"), selection: $controller.preset) {
                    ForEach(TuningPreset.all + controller.customPresets) { preset in
                        Text("\(ToolkitStrings.text(preset.instrument)) · \(preset.name)").tag(preset)
                    }
                }
            } label: {
                Label(controller.preset.name, systemImage: "slider.horizontal.3")
            }
            .accessibilityLabel(ToolkitStrings.format("Tuning, %@", controller.preset.name))
            let shortcuts = quick.tunings(in: Array(quick.favoriteTunings + quick.recentTunings.filter { !quick.favoriteTunings.contains($0) }),
                                          custom: controller.customPresets)
            if !shortcuts.isEmpty {
                Menu(ToolkitStrings.text("Favorites & Recent")) {
                    ForEach(shortcuts) { preset in
                        Button(preset.name) { controller.preset = preset }
                    }
                }
            }
            VStack(spacing: 4) {
                Text(controller.reading.isHeld ? "—" : controller.reading.note?.description() ?? "—")
                    .font(.system(size: 38, weight: .semibold, design: .monospaced))
                Text(ToolkitStrings.text(direction)).font(.headline)
                if let cents {
                    Text(ToolkitStrings.format("%+.1f¢", cents)).monospacedDigit()
                }
                GeometryReader { proxy in
                    Capsule().fill(.secondary.opacity(0.25))
                        .overlay(alignment: .leading) {
                            Circle()
                                .fill(TunerTheme.accent)
                                .frame(width: 8, height: 8)
                                .offset(x: (proxy.size.width - 8) * (controller.reading.needleCents() + 50) / 100)
                                .opacity(cents == nil ? 0 : 1)
                        }
                }.frame(height: 8).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .tunerCard(padding: 12)

            Picker(ToolkitStrings.text("Target"), selection: $controller.stringSelection) {
                Text(ToolkitStrings.text("Auto")).tag(StringSelection.automatic)
                ForEach(strings) { string in
                    Text(string.noteName).tag(StringSelection.locked(string.id))
                }
            }
            if let message = controller.status.message, listening {
                Text(ToolkitStrings.text(message)).font(.caption)
                if controller.status == .permissionDenied {
                    Button(ToolkitStrings.text("Open Microphone Settings")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
            HStack {
                Button(ToolkitStrings.text(listening && controller.isRunning ? "Stop Listening" : "Start Listening")) {
                    if listening && controller.isRunning {
                        listening = false
                        controller.releaseCapture(for: owner)
                    } else {
                        listening = true
                        Task { await controller.requestCapture(for: owner) }
                    }
                }
                .buttonStyle(ToolkitButtonStyle(prominent: true))
                Button(ToolkitStrings.text("Reference")) {
                    let id: Int
                    if case .locked(let stringID) = controller.stringSelection { id = stringID }
                    else { id = controller.preset.strings.first?.id ?? 0 }
                    controller.playReferenceTone(stringIndex: id)
                }.disabled(controller.preset.strings.isEmpty)
            }
            DisclosureGroup(ToolkitStrings.text("Preferences")) {
                if needsStartButton {
                    Toggle(ToolkitStrings.text("Show pitch in menu bar"), isOn: $showsMenuBarPitch)
                } else {
                    Toggle(ToolkitStrings.text("Keep window on top"), isOn: $pinsMiniTuner)
                }
            }
            .toggleStyle(ToolkitToggleStyle())
            Divider()
            Button(ToolkitStrings.text("Open Guitar Toolkit")) {
                openWindow(id: "workspace")
                NSApp.activate(ignoringOtherApps: true)
            }
            Button(ToolkitStrings.text("Settings…")) {
                openSettings()
                NSApp.activate(ignoringOtherApps: true)
            }
            if needsStartButton {
                Button(ToolkitStrings.text("Open Mini Tuner")) {
                    openWindow(id: "mini-tuner")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            Button(ToolkitStrings.text("Quit Guitar Toolkit")) {
                controller.stopPlayback()
                controller.stop()
                NSApp.terminate(nil)
            }.keyboardShortcut("q")
        }
        .buttonStyle(ToolkitButtonStyle())
        .padding(14)
        .frame(width: 320)
        .background(TunerTheme.canvas)
        .background {
            if !needsStartButton { MiniWindowLevel(isFloating: pinsMiniTuner) }
        }
        .onDisappear {
            listening = false
            controller.releaseCapture(for: owner)
        }
    }

    private var cents: Double? {
        guard controller.isRunning, !controller.reading.isHeld else { return nil }
        return controller.reading.cents
    }

    private var direction: String {
        guard let cents else { return "No signal" }
        if controller.reading.isInTune { return "In tune" }
        return cents < 0 ? "Flat" : "Sharp"
    }
}

struct MenuTunerLabel: View {
    let controller: TunerController
    @AppStorage("showsMenuBarPitch") private var showsPitch = false
    @State private var title: String?

    var body: some View {
        Group {
            if let title, showsPitch {
                Label(title, systemImage: "tuningfork")
            } else {
                Image(systemName: "tuningfork").accessibilityLabel(ToolkitStrings.text("Guitar Toolkit"))
            }
        }
        .task(id: showsPitch) {
            guard showsPitch else { title = nil; return }
            while !Task.isCancelled {
                let reading = controller.reading
                if controller.isRunning, !reading.isHeld, let note = reading.note, let cents = reading.cents {
                    title = "\(note.description()) \(ToolkitStrings.format("%+.0f¢", cents))"
                } else {
                    title = nil
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
}

private struct MiniWindowLevel: NSViewRepresentable {
    let isFloating: Bool

    func makeNSView(context: Context) -> LevelView { LevelView() }
    func updateNSView(_ view: LevelView, context: Context) {
        view.level = isFloating ? .floating : .normal
        view.window?.level = view.level
    }

    final class LevelView: NSView {
        var level: NSWindow.Level = .normal

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.level = level
        }
    }
}
#endif
