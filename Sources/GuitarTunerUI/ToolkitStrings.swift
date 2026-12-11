import Foundation

public enum ToolkitStrings {
    // Xcode and swift run use SwiftPM's accessor. The standalone packaging script
    // copies the same bundle into the app's Resources directory.
    public static let bundle: Bundle = {
        if let url = Bundle.main.url(forResource: "GuitarTuner_GuitarTunerUI", withExtension: "bundle"),
           let bundled = Bundle(url: url) {
            return bundled
        }
        return .module
    }()

    /// English source text also serves as the fallback for an untranslated key.
    public static func text(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    public static func playableChordCount(_ count: Int) -> String {
        let pattern = bundle.localizedString(forKey: "Playable chord count",
                                             value: "%lld playable chords", table: nil)
        return String.localizedStringWithFormat(pattern, Int64(count))
    }

    public static func format(_ key: String, _ arguments: CVarArg...) -> String {
        format(key, arguments: arguments)
    }

    public static func format(_ key: String, arguments: [CVarArg]) -> String {
        String(format: text(key), locale: .current, arguments: arguments)
    }
}
