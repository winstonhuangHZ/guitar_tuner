import Foundation

/// Generates the sounds the app plays back: reference tones, chord references and
/// metronome clicks.
///
/// Everything is synthesised rather than bundled. A reference tone should sound like a
/// plucked string (a bare sine is harder to match against), a chord reference is several
/// of those at once, and a click is a short blip whose pitch marks the accent.
public enum ToneSynthesizer {
    /// Relative amplitudes of partials 1…6 of a plucked string.
    public static let pluckPartials: [Double] = [1.0, 0.55, 0.32, 0.2, 0.12, 0.07]

    /// A plucked-string-like tone with an exponential decay.
    public static func plucked(
        frequency: Double,
        duration: Double,
        sampleRate: Double,
        amplitude: Double = 0.5,
        decay: Double = 2.2,
        partials: [Double] = pluckPartials
    ) -> [Float] {
        guard frequency > 0, duration > 0, sampleRate > 0, !partials.isEmpty else { return [] }
        let count = max(1, Int(duration * sampleRate))
        var samples = [Float](repeating: 0, count: count)
        let nyquist = sampleRate / 2

        for (offset, weight) in partials.enumerated() {
            let partialFrequency = frequency * Double(offset + 1)
            guard partialFrequency < nyquist else { break }
            let step = 2 * Double.pi * partialFrequency / sampleRate
            for index in 0..<count {
                let time = Double(index) / sampleRate
                samples[index] += Float(amplitude * weight * exp(-time * decay) * sin(step * Double(index)))
            }
        }

        normalize(&samples, ceiling: 0.95)
        applyFades(&samples, sampleRate: sampleRate)
        return samples
    }

    /// Several notes at once, for a chord reference.
    public static func chord(
        frequencies: [Double],
        duration: Double,
        sampleRate: Double,
        amplitude: Double = 0.22,
        decay: Double = 1.1,
        partials: [Double] = pluckPartials
    ) -> [Float] {
        let playable = frequencies.filter { $0 > 0 }
        guard !playable.isEmpty, duration > 0, sampleRate > 0 else { return [] }
        let count = max(1, Int(duration * sampleRate))
        var samples = [Float](repeating: 0, count: count)
        let nyquist = sampleRate / 2
        let perNote = amplitude / Double(playable.count).squareRoot()

        for frequency in playable {
            for (offset, weight) in partials.enumerated() {
                let partialFrequency = frequency * Double(offset + 1)
                guard partialFrequency < nyquist else { break }
                let step = 2 * Double.pi * partialFrequency / sampleRate
                for index in 0..<count {
                    let time = Double(index) / sampleRate
                    samples[index] += Float(perNote * weight * exp(-time * decay) * sin(step * Double(index)))
                }
            }
        }

        normalize(&samples, ceiling: 0.9)
        applyFades(&samples, sampleRate: sampleRate)
        return samples
    }

    public struct GuitarPluck: Sendable {
        public let stringIndex: Int
        public let midiNumber: Int
        public let delay: Double
    }

    /// A downstroke follows the physical strings, even when their pitches are out of order.
    public static func guitarDownstroke(of voicing: ChordVoicing, capoFret: Int = 0) -> [GuitarPluck] {
        let notes = voicing.tuning.strings.indices.compactMap { index in
            voicing.note(forStringIndex: index).map { (index, $0.midiNumber + capoFret) }
        }
        guard let first = notes.first else { return [] }
        return notes.map { index, midi in
            GuitarPluck(stringIndex: index, midiNumber: midi, delay: Double(index - first.0) * 0.012)
        }
    }

    /// Render the sounding strings separately so muted strings are silent and doubled
    /// notes retain their individual pick attacks.
    public static func guitarStrum(
        _ voicing: ChordVoicing, capoFret: Int = 0, duration: Double, sampleRate: Double,
        referencePitch: Double = NoteMath.defaultReferencePitch
    ) -> [Float] {
        let plucks = guitarDownstroke(of: voicing, capoFret: capoFret)
        guard duration.isFinite, duration > 0, sampleRate.isFinite, sampleRate > 0, !plucks.isEmpty else { return [] }
        let count = max(1, Int(duration * sampleRate))
        var samples = [Float](repeating: 0, count: count)
        let amplitude = 0.55 / Double(plucks.count).squareRoot()
        let lastString = Double(max(1, voicing.tuning.strings.count - 1))
        for pluck in plucks {
            guard !Task.isCancelled else { return [] }
            let start = Int((pluck.delay * sampleRate).rounded())
            guard start < count else { break }
            let position = Double(pluck.stringIndex) / lastString
            let attack = 0.0035 - 0.002 * position
            let decay = 1.5 + 1.65 * position
            let fundamental = NoteMath.frequency(midiNumber: Double(pluck.midiNumber), referencePitch: referencePitch)
            for (index, weight) in pluckPartials.enumerated() {
                let harmonic = Double(index + 1)
                let frequency = fundamental * harmonic
                guard frequency < sampleRate / 2 else { break }
                let step = 2 * Double.pi * frequency / sampleRate
                let strength = amplitude * weight * pow(0.83 + 0.32 * position, Double(index))
                let damping = exp(-(decay + Double(index) * (0.9 + position)) / sampleRate)
                var level = strength
                for frame in start..<count {
                    let offset = Double(frame - start)
                    let envelope = min(1, offset / (attack * sampleRate))
                    samples[frame] += Float(level * envelope * sin(step * offset))
                    level *= damping
                }
            }
        }
        applyFades(&samples, sampleRate: sampleRate)
        normalize(&samples, ceiling: 0.82)
        return samples
    }

    public static func learningAudio(
        _ question: LearningQuestion, sampleRate: Double, referencePitch: Double, volume: Double
    ) -> [Float] {
        let partials: [Double]
        switch question.timbre {
        case 1: partials = [1, 0.18, 0.40, 0.11]
        case 2: partials = [1, 0.72, 0.12, 0.22, 0.06]
        default: partials = pluckPartials
        }
        var output: [Float] = []
        for (index, notes) in question.audio.enumerated() {
            guard !Task.isCancelled else { return [] }
            let duration = question.audioDuration(at: index)
            if notes.isEmpty {
                output += Array(repeating: 0, count: Int(sampleRate * duration))
                continue
            }
            let samples: [Float]
            if let strokes = question.guitarVoicings, strokes.indices.contains(index), let shape = strokes[index] {
                samples = guitarStrum(shape, capoFret: question.guitarCapo ?? 0, duration: duration,
                                     sampleRate: sampleRate, referencePitch: referencePitch)
            } else {
                let frequencies = notes.map { NoteMath.frequency(midiNumber: $0, referencePitch: referencePitch) }
                samples = chord(frequencies: frequencies, duration: duration, sampleRate: sampleRate, partials: partials)
            }
            let peak = samples.reduce(Float.zero) { max($0, abs($1)) }
            let gain = peak > 0 ? Float(min(1, max(0, volume))) * 0.8 / peak : 0
            output += samples.map { $0 * gain }
        }
        return Task.isCancelled ? [] : output
    }

    /// Metronome click.
    public static func click(
        accented: Bool,
        sampleRate: Double,
        amplitude: Double = 0.8
    ) -> [Float] {
        plucked(
            frequency: accented ? 1760.0 : 1174.0,
            duration: accented ? 0.055 : 0.04,
            sampleRate: sampleRate,
            amplitude: amplitude,
            decay: accented ? 90 : 130,
            partials: [1.0, 0.35]
        )
    }

    /// Frequencies of a chord shape, in tuning order.
    public static func frequencies(
        of voicing: ChordVoicing,
        capoFret: Int = 0,
        referencePitch: Double = NoteMath.defaultReferencePitch
    ) -> [Double] {
        voicing.notes.map {
            NoteMath.frequency(midiNumber: Double($0.midiNumber + capoFret), referencePitch: referencePitch)
        }
    }

    private static func normalize(_ samples: inout [Float], ceiling: Float) {
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > ceiling else { return }
        let scale = ceiling / peak
        for index in samples.indices { samples[index] *= scale }
    }

    /// Short fades so a scheduled buffer never starts or ends with a click.
    private static func applyFades(_ samples: inout [Float], sampleRate: Double) {
        let fade = min(samples.count / 2, max(1, Int(0.004 * sampleRate)))
        guard fade > 1, samples.count > 2 * fade else { return }
        for index in 0..<fade {
            let gain = Float(index) / Float(fade)
            samples[index] *= gain
            samples[samples.count - 1 - index] *= gain
        }
    }
}
