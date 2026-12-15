import Foundation

/// Counts of how Viralmark was used, per day, for the Dashboard. Only numbers are kept (no
/// text), on this Mac only, in ~/Library/Application Support/Viralmark/stats.json. The input
/// method adds to them; the app reads them.
public struct DayStats: Codable, Equatable, Sendable {
    /// Words finished in each language.
    public var englishWords = 0
    public var tamilWords = 0
    /// Words changed by autocorrect, and how many of those were undone.
    public var autocorrections = 0
    public var undone = 0
    /// Suggestions taken on purpose while typing a word: arrow keys, Tab, a number or a click.
    public var picked = 0
    /// Next-word suggestions taken (nothing typed yet).
    public var predictionsUsed = 0
    /// Letters typed for finished words, and letters the suggestions typed instead.
    public var lettersTyped = 0
    public var lettersSaved = 0

    public init() {}

    public var words: Int { englishWords + tamilWords }

    public static func + (a: DayStats, b: DayStats) -> DayStats {
        var s = DayStats()
        s.englishWords = a.englishWords + b.englishWords
        s.tamilWords = a.tamilWords + b.tamilWords
        s.autocorrections = a.autocorrections + b.autocorrections
        s.undone = a.undone + b.undone
        s.picked = a.picked + b.picked
        s.predictionsUsed = a.predictionsUsed + b.predictionsUsed
        s.lettersTyped = a.lettersTyped + b.lettersTyped
        s.lettersSaved = a.lettersSaved + b.lettersSaved
        return s
    }

    public init(from decoder: Decoder) throws {
        // Fields added later are missing from older files.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func n(_ k: CodingKeys) -> Int { (try? c.decode(Int.self, forKey: k)) ?? 0 }
        englishWords = n(.englishWords)
        tamilWords = n(.tamilWords)
        autocorrections = n(.autocorrections)
        undone = n(.undone)
        picked = n(.picked)
        predictionsUsed = n(.predictionsUsed)
        lettersTyped = n(.lettersTyped)
        lettersSaved = n(.lettersSaved)
    }
}

public struct UsageStats: Codable, Equatable, Sendable {
    /// Keyed by day, "2026-12-15", in the Mac's time zone.
    public var days: [String: DayStats] = [:]

    /// About 13 months are kept.
    public static let maxDays = 400

    public init() {}

    public static func dayKey(_ date: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Changes today's counts.
    public mutating func update(on date: Date = Date(), _ change: (inout DayStats) -> Void) {
        let key = Self.dayKey(date)
        var day = days[key] ?? DayStats()
        change(&day)
        days[key] = day
        if days.count > Self.maxDays {
            for old in days.keys.sorted().prefix(days.count - Self.maxDays) { days[old] = nil }
        }
    }

    /// The counts for each of the last `count` days, oldest first, including days with nothing.
    public func lastDays(_ count: Int, endingOn end: Date = Date(), calendar: Calendar = .current) -> [(date: Date, stats: DayStats)] {
        let today = calendar.startOfDay(for: end)
        return (0..<count).reversed().compactMap { back in
            guard let date = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            return (date, days[Self.dayKey(date, calendar: calendar)] ?? DayStats())
        }
    }

    /// All the counts of the last `count` days added up.
    public func total(lastDays count: Int, endingOn end: Date = Date()) -> DayStats {
        lastDays(count, endingOn: end).reduce(DayStats()) { $0 + $1.stats }
    }

    public var allTime: DayStats { days.values.reduce(DayStats(), +) }

    // MARK: Saving

    public static func load(from url: URL = ViralmarkPaths.stats) -> UsageStats {
        guard let data = try? Data(contentsOf: url),
              let stats = try? JSONDecoder().decode(UsageStats.self, from: data)
        else { return UsageStats() }
        return stats
    }

    public func save(to url: URL = ViralmarkPaths.stats) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
