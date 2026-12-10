import Foundation

/// Intervals in semitones above the root. Labels are scale degrees, not key spellings.
public enum GuitarScale: String, CaseIterable, Identifiable, Sendable {
    case major = "Major", naturalMinor = "Natural minor", harmonicMinor = "Harmonic minor"
    case melodicMinor = "Melodic minor (ascending)", majorPentatonic = "Major pentatonic"
    case minorPentatonic = "Minor pentatonic", blues = "Minor blues", majorBlues = "Major blues"
    case dorian = "Dorian", phrygian = "Phrygian", lydian = "Lydian", mixolydian = "Mixolydian"
    case locrian = "Locrian", wholeTone = "Whole tone", diminished = "Diminished (whole–half)"
    case diminishedHalf = "Diminished (half–whole)", chromatic = "Chromatic"
    public var id: String { rawValue }
    public var intervals: [Int] {
        switch self {
        case .major: [0,2,4,5,7,9,11]
        case .naturalMinor: [0,2,3,5,7,8,10]
        case .harmonicMinor: [0,2,3,5,7,8,11]
        case .melodicMinor: [0,2,3,5,7,9,11]
        case .majorPentatonic: [0,2,4,7,9]
        case .minorPentatonic: [0,3,5,7,10]
        case .blues: [0,3,5,6,7,10]
        case .majorBlues: [0,2,3,4,7,9]
        case .dorian: [0,2,3,5,7,9,10]
        case .phrygian: [0,1,3,5,7,8,10]
        case .lydian: [0,2,4,6,7,9,11]
        case .mixolydian: [0,2,4,5,7,9,10]
        case .locrian: [0,1,3,5,6,8,10]
        case .wholeTone: [0,2,4,6,8,10]
        case .diminished: [0,2,3,5,6,8,9,11]
        case .diminishedHalf: [0,1,3,4,6,7,9,10]
        case .chromatic: Array(0..<12)
        }
    }
    public func interval(for note: Note, root: NoteName) -> Int? {
        let value = (note.name.rawValue - root.rawValue + 12) % 12
        return intervals.contains(value) ? value : nil
    }
    public static func degree(_ interval: Int) -> String {
        ["1", "♭2", "2", "♭3", "3", "4", "♭5", "5", "♭6", "6", "♭7", "7"][interval]
    }
}
