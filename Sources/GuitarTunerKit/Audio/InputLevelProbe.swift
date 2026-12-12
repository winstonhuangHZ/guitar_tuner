#if canImport(AVFoundation)
import AVFoundation
import Foundation

/// Opt-in tap diagnostics. Stores only aggregate levels, never PCM. The callback
/// never waits for the reader or writes to a log.
final class InputLevelProbe: @unchecked Sendable {
    struct Channel {
        var squares: Double = 0
        var peak: Float = 0
        var samples = 0
    }

    private let lock = NSLock()
    private var channels: [Channel]

    init(channelCount: Int) {
        channels = Array(repeating: Channel(), count: channelCount)
    }

    func measure(_ buffer: AVAudioPCMBuffer) {
        guard let source = buffer.floatChannelData, lock.try() else { return }
        defer { lock.unlock() }
        let frames = Int(buffer.frameLength)
        for index in 0..<min(channels.count, Int(buffer.format.channelCount)) {
            var peak: Float = 0
            let channel = source[index]
            for frame in 0..<frames { peak = max(peak, abs(channel[frame])) }
            channels[index].squares += Double(VectorMath.dot(channel, channel, count: frames))
            channels[index].peak = max(channels[index].peak, peak)
            channels[index].samples += frames
        }
    }

    func drain() -> String {
        lock.lock()
        let levels = channels.map { channel in
            let rms = channel.samples > 0 ? sqrt(channel.squares / Double(channel.samples)) : 0
            return String(format: "%.8f/%.8f/%d", rms, channel.peak, channel.samples)
        }
        for index in channels.indices { channels[index] = Channel() }
        lock.unlock()
        return levels.joined(separator: ",")
    }
}
#endif
