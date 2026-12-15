import Foundation

/// Settings shared by the Viralmark app (where you change them) and the input method (which
/// reads them). Stored as JSON in ~/Library/Application Support/Viralmark/settings.json.
public struct ViralmarkSettings: Codable, Equatable, Sendable {
    public enum SuggestionStyle: String, Codable, CaseIterable, Sendable {
        /// A small bar of suggestions under the text, like a phone keyboard.
        case bar
        /// The rest of the likely word in grey, right in the text. Tab accepts it.
        case inline
    }

    public var style: SuggestionStyle = .bar
    public var autocorrectEnglish = true
    public var autocorrectTamil = true
    /// Suggest the next word after Space.
    public var predictNextWord = true
    /// Learn the words you type (kept on this Mac only).
    public var learnWords = true
    /// How many suggestions the bar shows.
    public var suggestionCount = 4
    /// 2 from version 0.1.1, when the bar went from 3 suggestions to 4.
    public var version = 2

    public init() {}

    public init(from decoder: Decoder) throws {
        // Missing keys (from an older version) fall back to the defaults.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ViralmarkSettings()
        style = (try? c.decode(SuggestionStyle.self, forKey: .style)) ?? d.style
        autocorrectEnglish = (try? c.decode(Bool.self, forKey: .autocorrectEnglish)) ?? d.autocorrectEnglish
        autocorrectTamil = (try? c.decode(Bool.self, forKey: .autocorrectTamil)) ?? d.autocorrectTamil
        predictNextWord = (try? c.decode(Bool.self, forKey: .predictNextWord)) ?? d.predictNextWord
        learnWords = (try? c.decode(Bool.self, forKey: .learnWords)) ?? d.learnWords
        // Settings saved before version 2 had 3 suggestions as the default; they now get 4.
        let savedVersion = (try? c.decode(Int.self, forKey: .version)) ?? 1
        let savedCount = (try? c.decode(Int.self, forKey: .suggestionCount)) ?? d.suggestionCount
        suggestionCount = min(5, max(1, savedVersion < 2 ? max(savedCount, d.suggestionCount) : savedCount))
    }

    public func autocorrect(for language: Language) -> Bool {
        language == .english ? autocorrectEnglish : autocorrectTamil
    }

    public static func load(from url: URL = ViralmarkPaths.settings) -> ViralmarkSettings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(ViralmarkSettings.self, from: data)
        else { return ViralmarkSettings() }
        return settings
    }

    public func save(to url: URL = ViralmarkPaths.settings) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    /// Posted (as a distributed notification) when the app changes settings or clears learned
    /// words, so the input method reloads.
    public static let changedNotification = "dev.satheez.viralmark.settingsChanged"
}

/// Where Viralmark keeps its files and what its parts are called.
public enum ViralmarkPaths {
    public static let inputMethodBundleID = "dev.satheez.inputmethod.Viralmark"
    public static let inputMethodBundleName = "ViralmarkInput.app"

    public static func modeID(_ language: Language) -> String {
        language == .english ? "\(inputMethodBundleID).English" : "\(inputMethodBundleID).Tamil"
    }

    public static func language(forModeID id: String?) -> Language {
        guard let id else { return .english }
        return id.hasSuffix(".Tamil") ? .tamil : .english
    }

    public static var support: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Viralmark", isDirectory: true)
    }

    public static var settings: URL { support.appendingPathComponent("settings.json") }

    /// Usage counts for the Dashboard (numbers only).
    public static var stats: URL { support.appendingPathComponent("stats.json") }

    public static func personalWords(_ language: Language) -> URL {
        support.appendingPathComponent("learned-\(language.rawValue).json")
    }

    /// ~/Library/Input Methods, where the input method is installed for this user.
    public static var inputMethods: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Input Methods", isDirectory: true)
    }

    public static var installedInputMethod: URL {
        inputMethods.appendingPathComponent(inputMethodBundleName, isDirectory: true)
    }
}
