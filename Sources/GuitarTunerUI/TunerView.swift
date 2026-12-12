import GuitarTunerKit
import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The full tuner screen, shared by the iOS and macOS apps.
public struct TunerView: View {
    @Bindable public var controller: TunerController
    @Environment(\.scenePhase) private var scenePhase
    /// Set when the app is backgrounded while listening, so the engine can be released
    /// (microphone indicator off, no idle capture) and brought back on return.
    @State private var captureOwner = UUID()
    @State private var wantsCapture = MicrophonePermission.current == .granted
    @AppStorage("toolkitKeepScreenAwake") private var keepsScreenAwake = false
    @State private var resumeWhenActive = false
    @State private var showsSignalDetails = false

    public init(controller: TunerController) {
        self.controller = controller
    }

    public var body: some View {
        ZStack {
            TunerTheme.background
            #if os(macOS)
            macLayout
            #else
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if let message = statusMessage {
                        statusBanner(message)
                    }
                    VoiceIsolationNotice(controller: controller)
                    TunerLiveGauge(controller: controller)
                    if let suggestion = controller.suggestedString {
                        HStack {
                            Text(ToolkitStrings.format("Are you tuning %@?", suggestion.detailedName))
                            Spacer()
                            Button(ToolkitStrings.text("Select")) { controller.stringSelection = .locked(suggestion.id) }
                        }
                        .font(.caption)
                        .tunerCard()
                    }
                    TunerPrimaryButton(controller: controller, wantsCapture: $wantsCapture, owner: captureOwner)
                    StringPickerView(
                        preset: controller.preset,
                        selection: controller.stringSelection,
                        referencePitch: controller.referencePitch,
                        detectedStringID: controller.detectedStringID,
                        onSelect: { controller.stringSelection = $0 }
                    )
                    .tunerCard()
                    TunerControlsView(controller: controller)
                        .tunerCard()
                    DisclosureGroup(ToolkitStrings.text("Signal details")) {
                        VStack(spacing: 16) {
                            LevelMeterView(
                                level: controller.reading.level,
                                rms: controller.reading.rms,
                                gate: controller.reading.gate,
                                clarity: controller.reading.clarity,
                                isSignalPresent: controller.reading.isSignalPresent
                            )
                            .tunerCard()
                            spectrumCard
                            historyCard
                        }
                        .padding(.top, 12)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.vertical, 8)
                    footer
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            #endif
        }
        .sheet(isPresented: $showsSignalDetails) {
            VStack(alignment: .leading, spacing: 16) {
                HStack { Text(ToolkitStrings.text("Signal details")).font(.title2.weight(.semibold)); Spacer(); Button(ToolkitStrings.text("Done")) { showsSignalDetails = false } }
                LevelMeterView(level: controller.reading.level, rms: controller.reading.rms, gate: controller.reading.gate, clarity: controller.reading.clarity, isSignalPresent: controller.reading.isSignalPresent).tunerCard()
                spectrumCard
                historyCard
                footer
            }
            .padding(TunerTheme.pageInset)
            #if os(macOS)
            .frame(minWidth: 520)
            #endif
        }
        .task(id: wantsCapture) {
            if wantsCapture { await controller.requestCapture(for: captureOwner, workload: .spectrum) }
            else { controller.releaseCapture(for: captureOwner) }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                resumeWhenActive = wantsCapture
                controller.releaseCapture(for: captureOwner)
            case .active:
                guard resumeWhenActive else { return }
                resumeWhenActive = false
                Task { await controller.requestCapture(for: captureOwner, workload: .spectrum) }
            default:
                break
            }
        }
        .onDisappear {
            controller.releaseCapture(for: captureOwner)
            #if os(iOS)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
        }
        #if os(iOS)
        .onChange(of: staysAwake, initial: true) { _, awake in
            UIApplication.shared.isIdleTimerDisabled = awake
        }
        #endif
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 560)
        #endif
    }

    private var staysAwake: Bool {
        keepsScreenAwake && wantsCapture && controller.isRunning && scenePhase == .active
    }

    #if os(macOS)
    private var macLayout: some View {
        GeometryReader { geometry in
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    header
                    Button(ToolkitStrings.text("Signal details"), systemImage: "waveform.path") { showsSignalDetails = true }
                        .buttonStyle(ToolkitButtonStyle())
                }
                if let message = statusMessage { statusBanner(message) }
                VoiceIsolationNotice(controller: controller)
                if geometry.size.width >= 710 {
                    HStack(alignment: .top, spacing: 18) {
                        MacLiveTunerPanel(controller: controller, wantsCapture: $wantsCapture, owner: captureOwner)
                            .frame(minWidth: 380, maxWidth: .infinity)
                        TunerControlsView(controller: controller).tunerCard()
                            .frame(minWidth: 250, idealWidth: 290, maxWidth: 330)
                    }
                } else {
                    VStack(spacing: 16) {
                        MacLiveTunerPanel(controller: controller, wantsCapture: $wantsCapture, owner: captureOwner)
                        TunerControlsView(controller: controller).tunerCard()
                    }
                }
            }
            .padding(TunerTheme.pageInset)
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        }
    }
    #endif

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ToolkitStrings.text("Tuner"))
                    .toolkitPageTitle()
                HStack(spacing: 6) {
                    Text(ToolkitStrings.format("Input mode: %@", ToolkitStrings.text(controller.inputMode.displayName)))
                    if controller.capoFret > 0 {
                        Text(ToolkitStrings.format("Capo %@", controller.capoFret.formatted()))
                            .foregroundStyle(TunerTheme.accent)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            statusPill
        }
    }

    private var statusPill: some View {
        let tone: Color = switch controller.status {
        case .running: TunerTheme.inTune
        case .requestingPermission: TunerTheme.accent
        case .permissionDenied, .failed: TunerTheme.sharp
        case .idle: TunerTheme.idle
        }

        return HStack(spacing: 6) {
            Circle()
                .fill(tone)
                .frame(width: 8, height: 8)
            Text(ToolkitStrings.text(statusText))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(TunerTheme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(tone.opacity(0.35), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.05), radius: 6, x: 0, y: 2)
    }

    private var statusText: String {
        switch controller.status {
        case .idle: "Paused"
        case .requestingPermission: "Requesting access"
        case .running: "Listening"
        case .permissionDenied: "No access"
        case .failed: "Error"
        }
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ToolkitStrings.text("Stability")).tunerSectionTitle()
                Spacer()
                Text(ToolkitStrings.text("last 5 s"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            TuningHistoryView(
                samples: controller.history,
                toleranceCents: controller.inTuneToleranceCents
            )
        }
        .tunerCard()
    }

    private var spectrumCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ToolkitStrings.text("Spectrum")).tunerSectionTitle()
                Spacer()
                Text(spectrumDetail)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            SpectrumView(
                snapshot: controller.spectrum,
                fundamental: controller.reading.frequency,
                isActive: controller.isRunning,
                placeholder: ToolkitStrings.text(spectrumPlaceholder)
            )
            HStack(spacing: 12) {
                Label(ToolkitStrings.text("fundamental"), systemImage: "line.diagonal")
                    .foregroundStyle(TunerTheme.inTune)
                Label(ToolkitStrings.text("harmonics"), systemImage: "line.diagonal")
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .font(.caption2)
        }
        .tunerCard()
    }

    private var spectrumDetail: String {
        guard let peak = controller.spectrum.peakFrequency else {
            return ToolkitStrings.text("filtered input")
        }
        return ToolkitStrings.format("Strongest partial: %@", TunerFormat.frequency(peak))
    }

    private var spectrumPlaceholder: String {
        switch controller.status {
        case .running:
            controller.hasAudioFrames ? "no signal yet — play a string" : "starting the audio engine…"
        case .requestingPermission:
            "waiting for microphone access"
        case .permissionDenied:
            "microphone access is off"
        case .failed:
            "audio engine stopped"
        case .idle:
            "press start to analyse"
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if controller.sampleRate > 0 {
                Text(ToolkitStrings.format("%.1f kHz · analysis window 4096 samples · NSDF autocorrelation", controller.sampleRate / 1000))
            }
            Text(ToolkitStrings.text("Microphone audio never leaves the device and is not recorded."))
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .multilineTextAlignment(.center)
    }

    private var statusMessage: String? {
        controller.audioDiagnostic ?? controller.status.message
    }

    private func statusBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(TunerTheme.sharp)
            VStack(alignment: .leading, spacing: 8) {
                Text(ToolkitStrings.text(message))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if controller.status == .permissionDenied {
                        Button(ToolkitStrings.text("Open microphone settings")) {
                            openMicrophoneSettings()
                        }
                        .buttonStyle(ToolkitButtonStyle())
                        .controlSize(.small)
                    }
                    Button(ToolkitStrings.text("Try again")) {
                        Task { await controller.requestCapture(for: captureOwner, workload: .spectrum) }
                    }
                    .buttonStyle(ToolkitButtonStyle(prominent: true))
                    .controlSize(.small)
                }
            }
            Spacer()
        }
        .tunerCard()
    }

    private func openMicrophoneSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #elseif os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}

private extension PitchTarget.Kind {
    var string: InstrumentString? {
        if case let .string(value) = self { return value }
        return nil
    }
}

/// The live readings stay in this panel, leaving the settings form outside their update path.
#if os(macOS)
private struct MacLiveTunerPanel: View {
    var controller: TunerController
    @Binding var wantsCapture: Bool
    let owner: UUID
    var body: some View {
        VStack(spacing: 12) {
            TunerLiveGauge(controller: controller).frame(maxHeight: 310)
            if let suggestion = controller.suggestedString {
                HStack {
                    Text(ToolkitStrings.format("Are you tuning %@?", suggestion.detailedName))
                    Spacer()
                    Button(ToolkitStrings.text("Select")) { controller.stringSelection = .locked(suggestion.id) }
                }.font(.caption)
            }
            TunerPrimaryButton(controller: controller, wantsCapture: $wantsCapture, owner: owner)
            LiveStringPicker(controller: controller)
        }
    }
}
#endif

private struct LiveStringPicker: View {
    var controller: TunerController

    var body: some View {
        StringPickerView(preset: controller.preset, selection: controller.stringSelection,
                         referencePitch: controller.referencePitch,
                         detectedStringID: controller.detectedStringID,
                         onSelect: { controller.stringSelection = $0 })
            .tunerCard()
    }
}

private struct TunerLiveGauge: View {
    var controller: TunerController
    var body: some View {
        TunerGaugeView(
            reading: controller.reading,
            target: controller.displayTarget,
            toleranceCents: controller.inTuneToleranceCents,
            isActive: controller.isRunning
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 14)
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity)
        .background(
            RadialGradient(
                colors: [
                    TunerTheme.color(for: controller.reading.direction).opacity(controller.reading.isInTune ? 0.16 : 0.05),
                    .clear,
                ],
                center: .center,
                startRadius: 20,
                endRadius: 260
            )
        )
    }

}

private struct TunerPrimaryButton: View {
    var controller: TunerController
    @Binding var wantsCapture: Bool
    let owner: UUID
    var body: some View {
        Button {
            if wantsCapture && controller.isRunning {
                wantsCapture = false
            } else if !wantsCapture {
                wantsCapture = true
            } else {
                Task { await controller.requestCapture(for: owner, workload: .spectrum) }
            }
        } label: {
            HStack(spacing: 8) {
                if controller.status == .requestingPermission {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: wantsCapture && controller.isRunning ? "stop.fill" : "waveform")
                }
                Text(ToolkitStrings.text(wantsCapture && controller.isRunning ? "Stop listening" : "Start tuning"))
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(controller.isRunning ? TunerTheme.surface : TunerTheme.accent)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        controller.isRunning ? TunerTheme.hairline : Color.clear,
                        lineWidth: 1
                    )
            )
            .foregroundStyle(controller.isRunning ? Color.primary : TunerTheme.onAccent)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
    }

}
