import Foundation

public struct CustomProgression: Codable, Identifiable, Sendable {
    public struct Chord: Codable, Sendable {
        public var root: NoteName = .c
        public var quality: ChordQuality = .major
        public var beats = 4
        public init() {}
    }

    public var id = UUID()
    public var name = ""
    public var chords = [Chord()]
    public var tempo = 80.0
    public var meterID = MetronomePattern.commonTime.id
    public var key = ProgressionKey.cMajor
    public var roman = false
    public var capo = 0
    public var loops = false
    public var countIn = 0

    public init() {}

    public var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (1...24).contains(chords.count) &&
        chords.allSatisfy { (1...16).contains($0.beats) } &&
        (30...260).contains(tempo) && (0...12).contains(capo) && (0...2).contains(countIn) &&
        MetronomePattern.all.contains { $0.id == meterID }
    }

    public func resolve(tuning: TuningPreset) throws -> Progression {
        guard isValid else { throw ResolutionError.invalid }
        let steps = try chords.enumerated().map { index, chord in
            let root = roman ? InstrumentCalculations.transpose(key.tonic, by: chord.root.rawValue) : chord.root
            guard let voicing = ChordVoicingSearch.find(root: root, quality: chord.quality, tuning: tuning, limit: 8)
                .first(where: { $0.pitchClasses.isSubset(of: $0.chordPitchClasses) && $0.hasAllDefiningTones &&
                    (chord.quality != .power || $0.pitchClasses.count == 2) }) else {
                throw ResolutionError.noShape(root.sharpName + chord.quality.symbol)
            }
            return ProgressionStep(id: index, voicing: voicing, beats: chord.beats,
                                   degree: roman ? Self.degrees[chord.root.rawValue] : "")
        }
        return Progression(id: id.uuidString, templateID: id.uuidString, name: name, detail: "",
                           key: key, steps: steps, defaultTempo: tempo)
    }

    public static let degrees = ["I", "♭II", "II", "♭III", "III", "IV", "♯IV", "V", "♭VI", "VI", "♭VII", "VII"]

    public enum ResolutionError: LocalizedError {
        case invalid
        case noShape(String)

        public var errorDescription: String? {
            switch self {
            case .invalid: "Add a name and at least one chord. Check tempo, meter, capo, and beat counts."
            case .noShape(let chord): "No playable shape for \(chord) in the selected tuning."
            }
        }
    }
}
