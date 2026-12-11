import Foundation

public enum RhythmTaps {
    /// Compare relative tap times after the first tap establishes the starting point.
    public static func matches(_ taps: [Double], offsets: [Int], beatSeconds: Double,
                               tolerance: Double = 0.12) -> Bool {
        guard let first = taps.first, let origin = offsets.first,
              taps.count == offsets.count, taps.count > 1 else { return false }
        return zip(taps, offsets).allSatisfy { tap, offset in
            abs(tap - first - Double(offset - origin) * beatSeconds) <= tolerance
        }
    }
}
