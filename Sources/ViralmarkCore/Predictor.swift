import Foundation

/// One suggestion in the bar.
public struct Suggestion: Equatable, Sendable {
    public enum Kind: String, Sendable {
        /// Exactly what was typed (English), kept as is.
        case typed
        /// A real word for what was typed: the typed word with fixed capitals, or a Tamil spelling.
        case word
        /// A fix for a typo.
        case correction
        /// A longer word that starts with what was typed.
        case completion
        /// The next word, before anything is typed.
        case prediction
        /// The Tamil letters for a word that is not in the word list (a name, say).
        case transliteration
    }

    public let text: String
    public let kind: Kind

    public init(_ text: String, _ kind: Kind) {
        self.text = text
        self.kind = kind
    }
}

/// The typing brain for one language: suggestions while typing, the next word, autocorrect, and
/// learning from what you type. Pure logic with no macOS dependencies, so it is unit-tested.
public final class Predictor {
    public let language: Language
    public let words: WordTrie
    public let pairs: PairTable
    public let personal: PersonalWords

    public var autocorrectEnabled = true
    public var learningEnabled = true

    public init(language: Language, words: WordTrie, pairs: PairTable? = nil, personal: PersonalWords? = nil) {
        self.language = language
        self.words = words
        self.pairs = pairs ?? PairTable(lowercasesKeys: language == .english)
        self.personal = personal ?? PersonalWords(lowercasesKeys: language == .english)
        // Words you have used become part of the word list, so they are completed and never
        // "corrected".
        for (word, count) in self.personal.words where !words.contains(word) {
            words.insert(word, count: Self.personalBaseCount + count)
        }
    }

    /// The count given to a word you typed that the word list did not have: about as common as
    /// an everyday word, so your own names come up in suggestions.
    static let personalBaseCount: UInt32 = 20_000

    // MARK: While typing a word

    /// What to show in the text while the word is being typed: the letters for English, the best
    /// Tamil spelling so far for Tamil.
    public func composingText(for typed: String) -> String {
        switch language {
        case .english:
            return typed
        case .tamil:
            if let best = TamilPhonetic.matches(for: typed, in: words, completionsPerSpelling: 0, limit: 1).first,
               best.isExact, !personal.isBlocked(words.words[best.index]) {
                return words.words[best.index]
            }
            return TamilPhonetic.transliterate(typed)
        }
    }

    /// Suggestions while a word is being typed. The first is what Space types.
    public func suggestions(for typed: String, after previous: String?, limit: Int = 3) -> [Suggestion] {
        guard !typed.isEmpty else { return predictions(after: previous, limit: limit) }
        var list: [Suggestion]
        switch language {
        case .english: list = englishSuggestions(typed, previous)
        case .tamil: list = tamilSuggestions(typed, previous)
        }
        var seen = Set<String>()
        list = list.filter { seen.insert($0.text).inserted }
        return Array(list.prefix(max(limit, 1)))
    }

    /// The text Space types for this word.
    public func commitText(for typed: String, after previous: String?) -> String {
        suggestions(for: typed, after: previous, limit: 1).first?.text ?? typed
    }

    /// For the grey inline style: a longer word that the current word is likely the start of,
    /// or nil. The returned word starts with `composingText(for: typed)`.
    public func inlineCompletion(for typed: String, after previous: String?) -> String? {
        guard !typed.isEmpty else { return nil }
        let shown = composingText(for: typed)
        let prefixKey = words.key(for: shown)
        for s in suggestions(for: typed, after: previous, limit: 6) where s.kind == .completion || s.kind == .correction {
            if words.key(for: s.text).hasPrefix(prefixKey), s.text.count > shown.count {
                // Keep the user's own capital letters for the part already typed.
                return shown + s.text.dropFirst(shown.count)
            }
        }
        return nil
    }

    // MARK: Next word

    /// The most likely next words after `previous`, from your own typing first, then from the
    /// bundled word pairs. Empty at the start of a sentence if nothing is known.
    public func predictions(after previous: String?, limit: Int = 3) -> [Suggestion] {
        guard let previous, !previous.isEmpty else { return [] }
        var scores: [String: Double] = [:]
        for (w, n) in personal.following(previous) where !personal.isBlocked(w) {
            scores[w, default: 0] += 2.0 + log10(Double(n) + 1) * 2
        }
        for (w, n) in pairs.following(previous) where !personal.isBlocked(w) {
            scores[w, default: 0] += log10(Double(n) + 1)
        }
        return scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map { Suggestion($0.key, .prediction) }
    }

    // MARK: Learning

    /// Call when a word has been typed and kept (Space or punctuation after it).
    public func learn(_ word: String, after previous: String?) {
        guard learningEnabled, PersonalWords.isLearnable(word) else { return }
        personal.learn(word, after: previous)
        if !words.contains(word) {
            words.insert(word, count: Self.personalBaseCount + personal.count(of: word))
        }
    }

    // MARK: Scoring

    /// Higher is better: how common the word is, how often you use it, and how well it follows
    /// the previous word.
    func score(_ index: Int, after previous: String?) -> Double {
        let word = words.words[index]
        var s = log10(Double(words.counts[index]) + 1)
        let mine = personal.count(of: word)
        if mine > 0 { s += 1.0 + log10(Double(mine)) }
        if let previous {
            let p = pairs.count(previous, then: word)
            if p > 0 { s += 1.5 + 0.5 * log10(Double(p)) }
            if personal.following(previous).contains(where: { words.key(for: $0.word) == words.key(for: word) }) {
                s += 2.0
            }
        }
        return s
    }

    private func completions(underKey key: String, after previous: String?, excluding: Set<String>, limit: Int) -> [Suggestion] {
        guard let node = words.node(for: key) else { return [] }
        let candidates = words.best(under: node, limit: 40)
        return candidates
            .filter { !excluding.contains(words.key(for: words.words[$0])) && !personal.isBlocked(words.words[$0]) }
            .map { ($0, score($0, after: previous)) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .prefix(limit)
            .map { Suggestion(words.words[$0.0], .completion) }
    }

    // MARK: English

    private func englishSuggestions(_ typed: String, _ previous: String?) -> [Suggestion] {
        let key = words.key(for: typed)
        var result: [Suggestion] = []
        var first: Suggestion

        if autocorrectEnabled, let contraction = EnglishTyping.contractions[key] {
            // Checked first: "cant" and "wont" are dictionary words, but people mean can't, won't.
            first = Suggestion(EnglishTyping.matchCase(of: typed, contraction), .correction)
        } else if let i = words.index(of: typed), !personal.isBlocked(words.words[i]) {
            // A real word. Fix only the capital of names and "I" ("london" -> "London").
            let dictionary = words.words[i]
            if typed == typed.lowercased(), EnglishTyping.isCapitalisedName(dictionary) {
                first = Suggestion(dictionary, .word)
            } else {
                first = Suggestion(typed, .typed)
            }
        } else if let fixed = autocorrection(for: typed, after: previous) {
            first = Suggestion(fixed, .correction)
        } else {
            first = Suggestion(typed, .typed)
        }
        result.append(first)
        if first.text != typed { result.append(Suggestion(typed, .typed)) }
        let excluding: Set<String> = [key, words.key(for: first.text)]
        result += completions(underKey: key, after: previous, excluding: excluding, limit: 4).map {
            Suggestion(EnglishTyping.matchCase(of: typed, $0.text), .completion)
        }
        return result
    }

    /// The fix for an English typo, or nil to leave the word as typed.
    public func autocorrection(for typed: String, after previous: String?) -> String? {
        guard autocorrectEnabled, typed.count >= 2 else { return nil }
        let lower = typed.lowercased()
        if EnglishTyping.leaveAlone.contains(lower) { return nil }
        // Mixed capitals such as "iPhone" or "McDonald" are on purpose.
        let rest = typed.dropFirst()
        if rest != rest.lowercased() && typed != typed.uppercased() { return nil }
        if typed.contains(where: { $0.isNumber }) { return nil }
        if let contraction = EnglishTyping.contractions[lower] {
            return EnglishTyping.matchCase(of: typed, contraction)
        }
        let maxCost = typed.count <= 4 ? 1.0 : 2.0
        let hits = words.search(near: lower, maxCost: maxCost, costs: EnglishTyping.costs)
            .filter { !personal.isBlocked(words.words[$0.index]) && words.counts[$0.index] >= 1_000 }
        guard let best = hits.min(by: { a, b in
            let sa = a.cost - 0.1 * log10(Double(words.counts[a.index])) - contextBonus(a.index, previous)
            let sb = b.cost - 0.1 * log10(Double(words.counts[b.index])) - contextBonus(b.index, previous)
            return sa != sb ? sa < sb : a.index < b.index
        }) else { return nil }
        return EnglishTyping.matchCase(of: typed, words.words[best.index])
    }

    private func contextBonus(_ index: Int, _ previous: String?) -> Double {
        guard let previous else { return 0 }
        return pairs.count(previous, then: words.words[index]) > 0 ? 0.3 : 0
    }

    // MARK: Tamil

    private func tamilSuggestions(_ typed: String, _ previous: String?) -> [Suggestion] {
        let matches = TamilPhonetic.matches(for: typed, in: words, completionsPerSpelling: 4, limit: 12)
            .filter { !personal.isBlocked(words.words[$0.index]) }
        let exact = matches.filter(\.isExact)
        let completions = matches.filter { !$0.isExact }
        let literal = TamilPhonetic.transliterate(typed)

        // Within each group, re-rank with your own typing and the previous word.
        func ranked(_ list: [TamilPhonetic.Match]) -> [TamilPhonetic.Match] {
            list.sorted {
                let a = log10($0.score + 1) + score($0.index, after: previous) - log10(Double(words.counts[$0.index]) + 1)
                let b = log10($1.score + 1) + score($1.index, after: previous) - log10(Double(words.counts[$1.index]) + 1)
                return a != b ? a > b : $0.index < $1.index
            }
        }

        var result: [Suggestion] = []
        if exact.isEmpty {
            if let fixed = tamilCorrection(for: literal) {
                result.append(Suggestion(fixed, .correction))
            }
            result.append(Suggestion(literal, .transliteration))
        }
        result += ranked(exact).map { Suggestion(words.words[$0.index], .word) }
        result += ranked(completions).map { Suggestion(words.words[$0.index], .completion) }
        if !exact.isEmpty { result.append(Suggestion(literal, .transliteration)) }
        return result
    }

    /// A close real word for Tamil text that is not in the word list (a missed doubled letter,
    /// ல for ள, a short vowel for a long one), or nil.
    func tamilCorrection(for text: String) -> String? {
        let length = text.unicodeScalars.count
        guard autocorrectEnabled, length >= 4 else { return nil }
        // Long words get a little more room: சபிட்டென் (from `sapitten`) -> சாப்பிட்டேன்.
        let hits = words.search(near: text, maxCost: length >= 8 ? 1.3 : 1.0, costs: TamilTyping.costs)
            .filter { !personal.isBlocked(words.words[$0.index]) && words.counts[$0.index] >= 2_000 }
        guard let best = hits.min(by: { a, b in
            let sa = a.cost - 0.1 * log10(Double(words.counts[a.index]))
            let sb = b.cost - 0.1 * log10(Double(words.counts[b.index]))
            return sa != sb ? sa < sb : a.index < b.index
        }) else { return nil }
        return words.words[best.index]
    }
}
