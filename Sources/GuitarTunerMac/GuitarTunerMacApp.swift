import GuitarTunerKit
import GuitarTunerUI
import SwiftUI

#if os(macOS)
import AppKit

/// `swift run` launches a bare executable rather than a bundled app, so the process has
/// to promote itself to a regular app for the window, menu bar and microphone prompt to
/// behave normally.
final class GuitarTunerAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
#endif

@main
struct GuitarTunerMacApp: App {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("toolkitAppearance") private var appearance = "system"
    @State private var controller = TunerController()

    #if os(macOS)
    @NSApplicationDelegateAdaptor(GuitarTunerAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        #if os(macOS)
        Window(ToolkitStrings.text("Guitar Toolkit"), id: "workspace") {
            AppView(controller: controller)
                .preferredColorScheme(TunerTheme.preferredScheme(appearance))
        }
        .defaultSize(width: 1020, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu(LocalizedStringKey(ToolkitStrings.text("Tuner"))) {
                Button(ToolkitStrings.text("Open Guitar Toolkit")) { openWindow(id: "workspace") }
                    .keyboardShortcut("1", modifiers: [.command, .option])
                Button(ToolkitStrings.text("Open Mini Tuner")) { openWindow(id: "mini-tuner") }
                    .keyboardShortcut("2", modifiers: [.command, .option])
            }
        }
        MenuBarExtra {
            CompactTunerView(controller: controller, needsStartButton: true)
                .preferredColorScheme(TunerTheme.preferredScheme(appearance))
        } label: {
            MenuTunerLabel(controller: controller)
        }
        .menuBarExtraStyle(.window)

        Window(ToolkitStrings.text("Mini Tuner"), id: "mini-tuner") {
            CompactTunerView(controller: controller, needsStartButton: false)
                .preferredColorScheme(TunerTheme.preferredScheme(appearance))
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView(controller: controller)
                .preferredColorScheme(TunerTheme.preferredScheme(appearance))
        }
        #else
        WindowGroup { AppView(controller: controller) }
        #endif
    }
}
