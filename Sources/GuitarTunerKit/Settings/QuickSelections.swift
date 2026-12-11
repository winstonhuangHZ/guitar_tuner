import Foundation
import Observation

public struct ChordChoice: Codable, Hashable, Identifiable, Sendable {
    public let root: NoteName
    public let quality: ChordQuality
    public var id: String { "\(root.rawValue)-\(quality.rawValue)" }
    public var name: String { root.sharpName + quality.symbol }

    public init(root: NoteName, quality: ChordQuality) {
        self.root = root
        self.quality = quality
    }
}

@Observable
@MainActor
public final class QuickSelections {
    public static let shared = QuickSelections()
    public private(set) var recentTunings: [String] = []
    public private(set) var favoriteTunings: [String] = []
    public private(set) var recentChords: [ChordChoice] = []
    public private(set) var favoriteChords: [ChordChoice] = []

    private init() {
        recentTunings = read("recentTunings") ?? []
        favoriteTunings = read("favoriteTunings") ?? []
        recentChords = read("recentChords") ?? []
        favoriteChords = read("favoriteChords") ?? []
    }

    public func remember(tuning: TuningPreset) {
        recentTunings = Array(([tuning.id] + recentTunings.filter { $0 != tuning.id }).prefix(8))
        save(recentTunings, key: "recentTunings")
    }

    public func remember(chord: ChordChoice) {
        recentChords = Array(([chord] + recentChords.filter { $0 != chord }).prefix(8))
        save(recentChords, key: "recentChords")
    }

    public func toggleFavorite(tuning: TuningPreset) {
        if favoriteTunings.contains(tuning.id) { favoriteTunings.removeAll { $0 == tuning.id } }
        else { favoriteTunings.append(tuning.id) }
        save(favoriteTunings, key: "favoriteTunings")
    }

    public func toggleFavorite(chord: ChordChoice) {
        if favoriteChords.contains(chord) { favoriteChords.removeAll { $0 == chord } }
        else { favoriteChords.append(chord) }
        save(favoriteChords, key: "favoriteChords")
    }

    public func tunings(in ids: [String], custom: [TuningPreset]) -> [TuningPreset] {
        let available = TuningPreset.all + custom
        return ids.compactMap { id in available.first { $0.id == id } }
    }

    private func read<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: "quickSelections." + key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: "quickSelections." + key)
        }
    }
}
