import Foundation
@main struct Probe {
    static func main() {
        let ring = AudioSampleRingBuffer(capacity: 1024)
        let samples = [Float](repeating: 0.5, count: 4096)
        samples.withUnsafeBufferPointer { _ = ring.append($0) }
        print("append returned")
    }
}
