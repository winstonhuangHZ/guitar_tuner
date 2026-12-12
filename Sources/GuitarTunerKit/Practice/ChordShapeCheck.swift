import Foundation

/// Checks the expected pitches in physical string order. A microphone cannot identify
/// a string independently of its pitch, especially when two strings are in unison.
public struct ChordShapeCheck: Sendable {
    public struct Step: Equatable, Sendable {
        public let stringNumber: Int
        public let note: Note
    }

    public let steps: [Step]
    public private(set) var completed = 0
    public private(set) var heardWrongNote: Note?
    public var current: Step? { steps.indices.contains(completed) ? steps[completed] : nil }

    private let referencePitch: Double
    private var lastTime: TimeInterval
    private var lastRMS: Double
    private var quietSince: TimeInterval?
    private var onsetAt: TimeInterval?
    private var evidence: (frequency: Double, count: Int)?

    /// The voicing already contains its sounding tuning, including any capo offset.
    public init(voicing: ChordVoicing, referencePitch: Double, startedAt: TimeInterval, initialRMS: Double) {
        self.referencePitch = referencePitch
        lastTime = startedAt
        lastRMS = max(0, initialRMS)
        steps = voicing.tuning.strings.indices.compactMap { index in
            voicing.note(forStringIndex: index).map {
                Step(stringNumber: voicing.tuning.strings.count - index, note: $0)
            }
        }
    }

    public mutating func ingest(_ reading: TunerReading, playback: Bool) {
        guard let current, reading.timestamp.isFinite, reading.timestamp > lastTime,
              reading.rms.isFinite, reading.rms >= 0, reading.gate.isFinite, reading.gate > 0 else { return }
        let time = reading.timestamp
        if time - lastTime > 0.16 {
            quietSince = nil
            clearAttack()
        }
        let previousRMS = lastRMS
        lastTime = time
        lastRMS = reading.rms

        if playback {
            quietSince = nil
            clearAttack()
            return
        }
        if reading.rms < reading.gate {
            if quietSince == nil { quietSince = time }
            clearAttack()
            return
        }

        let afterQuiet = quietSince.map { time - $0 >= 0.09 } ?? false
        quietSince = nil
        let rising = reading.rms >= 1.8 * max(previousRMS, 0.5 * reading.gate)
        if afterQuiet || rising {
            onsetAt = time
            evidence = nil
        }
        guard let onsetAt, time - onsetAt <= 0.5 else { return }
        guard !reading.isHeld, reading.clarity >= 0.65,
              let frequency = reading.rawFrequency, frequency.isFinite, frequency > 0 else {
            evidence = nil
            return
        }

        if let evidence, abs(NoteMath.cents(from: frequency, to: evidence.frequency)) <= 25 {
            self.evidence = (evidence.frequency, evidence.count + 1)
        } else {
            evidence = (frequency, 1)
        }
        guard let evidence, evidence.count >= 3 else { return }

        let expected = NoteMath.frequency(of: current.note, referencePitch: referencePitch)
        if abs(NoteMath.cents(from: frequency, to: expected)) <= 35 {
            completed += 1
            heardWrongNote = nil
        } else {
            heardWrongNote = NoteMath.nearestNote(forFrequency: frequency, referencePitch: referencePitch)?.note
        }
        clearAttack()
    }

    private mutating func clearAttack() {
        onsetAt = nil
        evidence = nil
    }
}
