import Foundation

/// A tentative string guess based on a prior tuning; never changes the measured pitch.
public enum TuningSuggestion {
    public static func guess(frequency: Double, previous: TuningPreset, current: TuningPreset,
                             completed: Set<Int>, referencePitch: Double = 440) -> InstrumentString? {
        guard frequency.isFinite, frequency > 0, !completed.isEmpty,
              previous.strings.count == current.strings.count else { return nil }
        let remaining = previous.strings.filter { !completed.contains($0.id) }
        // A user may have tuned the same pitch class in a different octave. Prefer
        // exact-octave matches, then use octave equivalence only as a tentative hint.
        func distance(_ string: InstrumentString) -> Double {
            abs(string.centsDeviation(for: frequency, referencePitch: referencePitch))
        }
        func pitchClassDistance(_ string: InstrumentString) -> Double {
            let cents = string.centsDeviation(for: frequency, referencePitch: referencePitch)
            return abs(cents - (cents / 1200).rounded() * 1200)
        }
        let exact = remaining.min { distance($0) < distance($1) }
        if let exact, distance(exact) <= 35 { return current.string(id: exact.id) }
        guard let match = remaining.min(by: { pitchClassDistance($0) < pitchClassDistance($1) }),
              pitchClassDistance(match) <= 35 else { return nil }
        return current.string(id: match.id)
    }
}
