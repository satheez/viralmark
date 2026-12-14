import Foundation

/// The two typing languages.
public enum Language: String, Codable, CaseIterable, Sendable {
    case english = "en"
    case tamil = "ta"

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .tamil: return "தமிழ் Tamil"
        }
    }
}

/// Loads the bundled word lists (`words.tsv`) and word-pair counts (`pairs.tsv`).
public enum WordData {
    /// Reads "word<TAB>count" lines into a trie. Blank lines and lines starting with "#" are skipped.
    public static func loadWords(from url: URL, language: Language) throws -> WordTrie {
        let text = try String(contentsOf: url, encoding: .utf8)
        return parseWords(text, language: language)
    }

    public static func parseWords(_ text: String, language: Language) -> WordTrie {
        let trie = WordTrie(lowercasesKeys: language == .english)
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("#") { continue }
            let parts = line.split(separator: "\t", maxSplits: 1)
            guard let first = parts.first else { continue }
            let word = String(first).precomposedStringWithCanonicalMapping
            let count = parts.count > 1 ? UInt32(parts[1].trimmingCharacters(in: .whitespaces)) ?? 1 : 1
            trie.insert(word, count: max(count, 1))
        }
        return trie
    }

    /// Reads "word<TAB>next<TAB>count" lines.
    public static func loadPairs(from url: URL, language: Language) throws -> PairTable {
        let text = try String(contentsOf: url, encoding: .utf8)
        return parsePairs(text, language: language)
    }

    public static func parsePairs(_ text: String, language: Language) -> PairTable {
        var table = PairTable(lowercasesKeys: language == .english)
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("#") { continue }
            let parts = line.split(separator: "\t")
            guard parts.count >= 3, let n = UInt32(parts[2].trimmingCharacters(in: .whitespaces)) else { continue }
            table.add(String(parts[0]), String(parts[1]), count: n)
        }
        table.sortAll()
        return table
    }
}

/// For each word, the words that most often come next, most common first.
public struct PairTable: Sendable {
    public let lowercasesKeys: Bool
    private var next: [String: [(word: String, count: UInt32)]] = [:]

    public init(lowercasesKeys: Bool) {
        self.lowercasesKeys = lowercasesKeys
    }

    private func key(_ word: String) -> String { lowercasesKeys ? word.lowercased() : word }

    public mutating func add(_ word: String, _ following: String, count: UInt32) {
        next[key(word), default: []].append((following, count))
    }

    mutating func sortAll() {
        for k in next.keys {
            next[k]?.sort { $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
        }
    }

    public var isEmpty: Bool { next.isEmpty }

    public func following(_ word: String) -> [(word: String, count: UInt32)] {
        next[key(word)] ?? []
    }

    /// How often `following` comes after `word` (0 if never seen).
    public func count(_ word: String, then following: String) -> UInt32 {
        let k = key(following)
        return self.following(word).first { key($0.word) == k }?.count ?? 0
    }
}
