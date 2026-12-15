import Foundation

/// What Viralmark learns from your own typing, for one language: the words you use (including
/// names it didn't know) and which word you usually type after which. Stored only on this Mac,
/// as a small JSON file in Application Support. Nothing is learned in password fields, because
/// macOS does not send password typing to input methods.
public final class PersonalWords: Codable {
    public private(set) var words: [String: UInt32] = [:]
    public private(set) var pairs: [String: [String: UInt32]] = [:]
    /// Words the user removed; they are never suggested again unless typed and kept on purpose.
    public private(set) var blocked: Set<String> = []
    /// What the user picked for what they typed ("teh" -> the, "amma" -> அம்மா, "ok" -> ok),
    /// counted, so their usual choice comes first next time. Keyed by the letters typed.
    public private(set) var choices: [String: [String: UInt32]] = [:]

    public let lowercasesKeys: Bool

    /// Keeps the file small: when there are more entries than this, the rarest are dropped.
    public static let maxWords = 20_000
    public static let maxPairs = 40_000
    public static let maxChoices = 20_000

    public init(lowercasesKeys: Bool) {
        self.lowercasesKeys = lowercasesKeys
    }

    private func key(_ w: String) -> String { lowercasesKeys ? w.lowercased() : w }

    /// Records that `word` was typed, after `previous` (nil at the start of a sentence).
    public func learn(_ word: String, after previous: String?) {
        guard Self.isLearnable(word) else { return }
        blocked.remove(key(word))
        words[word, default: 0] &+= 1
        if let previous, Self.isLearnable(previous) {
            pairs[key(previous), default: [:]][word, default: 0] &+= 1
        }
        trimIfNeeded()
    }

    /// Records `word` after a longer context: two words ("see you") or the start of a sentence.
    /// The word itself is counted by `learn(_:after:)`.
    public func learnFollowing(_ word: String, context: String) {
        guard Self.isLearnable(word), !context.isEmpty else { return }
        pairs[key(context), default: [:]][word, default: 0] &+= 1
        trimIfNeeded()
    }

    // MARK: Choices

    /// Records that `word` was picked for the letters `typed`. An explicit pick (arrow keys, Tab,
    /// a number, a click) counts more than just pressing Space.
    public func recordChoice(_ word: String, for typed: String, weight: UInt32 = 1) {
        guard !typed.isEmpty, typed.count <= 40, (1...40).contains(word.count) else { return }
        choices[key(typed), default: [:]][word, default: 0] &+= weight
        if choices.count > Self.maxChoices {
            // Drop the letters picked for only once.
            choices = choices.filter { $0.value.values.reduce(0, &+) > 1 }
        }
    }

    /// Forgets that `word` was picked for `typed` (after the user undid it).
    public func forgetChoice(_ word: String, for typed: String) {
        let k = key(typed)
        choices[k]?[word] = nil
        if choices[k]?.isEmpty == true { choices[k] = nil }
    }

    /// The word the user usually picks for these letters, if any.
    public func choice(for typed: String) -> String? {
        guard let options = choices[key(typed)], !options.isEmpty else { return nil }
        return options.max { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }?.key
    }

    /// Stops suggesting a word, and forgets what was learned about it.
    public func forget(_ word: String) {
        let k = key(word)
        for w in words.keys where key(w) == k { words[w] = nil }
        pairs[k] = nil
        for p in pairs.keys {
            pairs[p] = pairs[p]?.filter { key($0.key) != k }
        }
        for t in choices.keys {
            choices[t] = choices[t]?.filter { key($0.key) != k }
        }
        choices = choices.filter { !$0.value.isEmpty }
        blocked.insert(k)
    }

    public func isBlocked(_ word: String) -> Bool { blocked.contains(key(word)) }

    public func count(of word: String) -> UInt32 {
        if let exact = words[word] { return exact }
        guard lowercasesKeys else { return 0 }
        let k = key(word)
        return words.first { key($0.key) == k }?.value ?? 0
    }

    public func following(_ word: String) -> [(word: String, count: UInt32)] {
        (pairs[key(word)] ?? [:])
            .map { (word: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
    }

    public func removeAll() {
        words = [:]
        pairs = [:]
        blocked = []
        choices = [:]
    }

    // MARK: Coding (files from older versions have no choices)

    private enum CodingKeys: String, CodingKey {
        case words, pairs, blocked, choices, lowercasesKeys
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lowercasesKeys = try c.decode(Bool.self, forKey: .lowercasesKeys)
        words = try c.decodeIfPresent([String: UInt32].self, forKey: .words) ?? [:]
        pairs = try c.decodeIfPresent([String: [String: UInt32]].self, forKey: .pairs) ?? [:]
        blocked = try c.decodeIfPresent(Set<String>.self, forKey: .blocked) ?? []
        choices = try c.decodeIfPresent([String: [String: UInt32]].self, forKey: .choices) ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(lowercasesKeys, forKey: .lowercasesKeys)
        try c.encode(words, forKey: .words)
        try c.encode(pairs, forKey: .pairs)
        try c.encode(blocked, forKey: .blocked)
        try c.encode(choices, forKey: .choices)
    }

    /// Only real words are learned: no numbers, no addresses, nothing very long.
    static func isLearnable(_ word: String) -> Bool {
        guard (1...40).contains(word.count) else { return false }
        return word.unicodeScalars.allSatisfy {
            CharacterSet.letters.contains($0) || CharacterSet.nonBaseCharacters.contains($0)
                || $0 == "'" || $0 == "\u{2019}" || $0 == "-"
        }
    }

    private func trimIfNeeded() {
        if words.count > Self.maxWords {
            let keep = words.sorted { $0.value > $1.value }.prefix(Self.maxWords * 9 / 10)
            words = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        let pairTotal = pairs.values.reduce(0) { $0 + $1.count }
        if pairTotal > Self.maxPairs {
            for (k, v) in pairs where v.count > 1 {
                pairs[k] = v.filter { $0.value > 1 }
            }
            pairs = pairs.filter { !$0.value.isEmpty }
        }
    }

    // MARK: Saving

    public static func load(from url: URL, lowercasesKeys: Bool) -> PersonalWords {
        guard let data = try? Data(contentsOf: url),
              let model = try? JSONDecoder().decode(PersonalWords.self, from: data),
              model.lowercasesKeys == lowercasesKeys
        else { return PersonalWords(lowercasesKeys: lowercasesKeys) }
        return model
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
