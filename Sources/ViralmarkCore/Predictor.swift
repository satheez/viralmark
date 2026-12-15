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
    /// The words that most often come after two words ("I want" -> to), keyed "first second".
    public let triples: PairTable
    public let personal: PersonalWords

    public var autocorrectEnabled = true
    public var learningEnabled = true

    public init(language: Language, words: WordTrie, pairs: PairTable? = nil, triples: PairTable? = nil,
                personal: PersonalWords? = nil) {
        self.language = language
        self.words = words
        self.pairs = pairs ?? PairTable(lowercasesKeys: language == .english)
        self.triples = triples ?? PairTable(lowercasesKeys: language == .english)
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

    /// Suggestions while a word is being typed. The first is what Space types, and the last is
    /// always exactly what was typed (the English letters, also in Tamil), so it can be kept
    /// even when it is not a word.
    public func suggestions(for typed: String, after previous: String?, earlier: String? = nil,
                            limit: Int = 4) -> [Suggestion] {
        guard !typed.isEmpty else { return predictions(after: previous, earlier: earlier, limit: limit) }
        let list = candidates(for: typed, Context(previous: previous, earlier: earlier), limit: limit)
        guard limit > 1 else { return Array(list.prefix(1)) }
        // English already lists the word as typed when it is the best choice.
        if list.first?.text == typed { return Array(list.prefix(limit)) }
        return Array(list.filter { $0.text != typed }.prefix(limit - 1)) + [Suggestion(typed, .typed)]
    }

    /// The text Space types for this word.
    public func commitText(for typed: String, after previous: String?, earlier: String? = nil) -> String {
        candidates(for: typed, Context(previous: previous, earlier: earlier), limit: 1).first?.text ?? typed
    }

    /// The ranked choices for a word, best first, without repeats.
    private func candidates(for typed: String, _ context: Context, limit: Int) -> [Suggestion] {
        guard !typed.isEmpty else { return [] }
        var list: [Suggestion]
        switch language {
        case .english: list = englishSuggestions(typed, context, want: limit)
        case .tamil: list = tamilSuggestions(typed, context)
        }
        // What the user picked for these letters before comes first.
        if let chosen = personal.choice(for: typed), chosen == typed || !personal.isBlocked(chosen) {
            var text = chosen
            if language == .english, typed.first?.isUppercase == true, let f = chosen.first, f.isLowercase {
                text = f.uppercased() + chosen.dropFirst()
            }
            let kind = text == typed ? Suggestion.Kind.typed : (list.first { $0.text == text }?.kind ?? .word)
            list.removeAll { $0.text == text }
            list.insert(Suggestion(text, kind), at: 0)
        }
        var seen = Set<String>()
        return list.filter { seen.insert($0.text).inserted }
    }

    /// Call when a word is finished: `word` was taken for the letters `typed`. `picked` is true
    /// for an explicit choice (arrow keys, Tab, a number, a click), which counts more.
    public func recordChoice(_ word: String, for typed: String, picked: Bool) {
        guard learningEnabled, !typed.isEmpty else { return }
        personal.recordChoice(word, for: typed, weight: picked ? 3 : 1)
    }

    /// Call when the user undid `word` and went back to `restored`.
    public func undoChoice(_ word: String, for typed: String, restored: String) {
        guard learningEnabled, !typed.isEmpty else { return }
        personal.forgetChoice(word, for: typed)
        personal.recordChoice(restored, for: typed, weight: 3)
    }

    /// For the grey inline style: a longer word that the current word is likely the start of,
    /// or nil. The returned word starts with `composingText(for: typed)`.
    public func inlineCompletion(for typed: String, after previous: String?, earlier: String? = nil) -> String? {
        guard !typed.isEmpty else { return nil }
        let shown = composingText(for: typed)
        let prefixKey = words.key(for: shown)
        for s in suggestions(for: typed, after: previous, earlier: earlier, limit: 6) where s.kind == .completion || s.kind == .correction {
            if words.key(for: s.text).hasPrefix(prefixKey), s.text.count > shown.count {
                // Keep the user's own capital letters for the part already typed.
                return shown + s.text.dropFirst(shown.count)
            }
        }
        return nil
    }

    // MARK: Next word

    /// The key for "the start of a sentence" in the word pairs: the words that usually begin one.
    public static let sentenceStart = "<s>"

    /// The most likely next words after `previous` (and the word before it, `earlier`), or the
    /// usual first words of a sentence when `previous` is nil.
    ///
    /// Each source gives a share of its own list (how often a word follows, out of all the words
    /// that follow): your own typing, the two-word table, and the one-word table. Your own typing
    /// counts most, so the keyboard adapts to you after a word or two.
    public func predictions(after previous: String?, earlier: String? = nil, limit: Int = 3) -> [Suggestion] {
        let last = (previous?.isEmpty ?? true) ? nil : previous
        var scores: [String: Double] = [:]
        var spelling: [String: String] = [:]

        func add(_ list: [(word: String, count: UInt32)], weight: Double, trust: Double = 0) {
            let total = list.reduce(0.0) { $0 + Double($1.count) }
            guard total > 0 else { return }
            for (w, n) in list where !personal.isBlocked(w) {
                let k = words.key(for: w)
                // How sure this source is grows with how many times it has seen the context.
                let sureness = trust > 0 ? min(1, total / trust) : 1
                scores[k, default: 0] += weight * sureness * Double(n) / total
                if spelling[k] == nil { spelling[k] = w }
            }
        }

        if let previous = last {
            if let earlier, !earlier.isEmpty {
                let key2 = Self.contextKey(earlier, previous)
                add(personal.following(key2), weight: 2.0, trust: 2)
                add(triples.following(key2), weight: 0.9)
            }
            add(personal.following(previous), weight: 1.4, trust: 3)
            add(pairs.following(previous), weight: 0.6)
        } else {
            add(personal.following(Self.sentenceStart), weight: 1.4, trust: 5)
            add(pairs.following(Self.sentenceStart), weight: 0.6)
        }
        return scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .compactMap { item -> Suggestion? in
                guard let stored = spelling[item.key] else { return nil }
                var word = stored
                // "i" learned or stored in lower case still shows as "I"; sentence starts get a capital.
                if language == .english, last == nil, let first = word.first, first.isLowercase {
                    word = first.uppercased() + word.dropFirst()
                }
                return Suggestion(word, .prediction)
            }
    }

    static func contextKey(_ earlier: String, _ previous: String) -> String { "\(earlier) \(previous)" }

    // MARK: Learning

    /// Call when a word has been typed and kept (Space or punctuation after it).
    public func learn(_ word: String, after previous: String?, earlier: String? = nil, startsSentence: Bool = false) {
        guard learningEnabled, PersonalWords.isLearnable(word) else { return }
        personal.learn(word, after: previous)
        if startsSentence {
            personal.learnFollowing(word, context: Self.sentenceStart)
        } else if let previous, let earlier, PersonalWords.isLearnable(previous), PersonalWords.isLearnable(earlier) {
            personal.learnFollowing(word, context: Self.contextKey(earlier, previous))
        }
        if !words.contains(word) {
            words.insert(word, count: Self.personalBaseCount + personal.count(of: word))
        }
    }

    // MARK: Scoring

    /// The words before the one being typed.
    struct Context {
        var previous: String?
        var earlier: String?
    }

    /// Higher is better: how common the word is, how often you use it, and how well it follows
    /// the words before it.
    func score(_ index: Int, after context: Context) -> Double {
        let word = words.words[index]
        var s = log10(Double(words.counts[index]) + 1)
        let mine = personal.count(of: word)
        if mine > 0 { s += 1.0 + log10(Double(mine)) }
        if let previous = context.previous {
            let p = pairs.count(previous, then: word)
            if p > 0 { s += 1.5 + 0.5 * log10(Double(p)) }
            if personal.following(previous).contains(where: { words.key(for: $0.word) == words.key(for: word) }) {
                s += 2.0
            }
            if let earlier = context.earlier {
                let key2 = Self.contextKey(earlier, previous)
                let t = triples.count(key2, then: word)
                if t > 0 { s += 1.5 + 0.5 * log10(Double(t)) }
                if personal.following(key2).contains(where: { words.key(for: $0.word) == words.key(for: word) }) {
                    s += 2.0
                }
            }
        }
        return s
    }

    private func completions(underKey key: String, after context: Context, excluding: Set<String>, limit: Int) -> [Suggestion] {
        guard let node = words.node(for: key) else { return [] }
        let candidates = words.best(under: node, limit: 40)
        return candidates
            .filter { !excluding.contains(words.key(for: words.words[$0])) && !personal.isBlocked(words.words[$0]) }
            .map { ($0, score($0, after: context)) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .prefix(limit)
            .map { Suggestion(words.words[$0.0], .completion) }
    }

    // MARK: English

    private func englishSuggestions(_ typed: String, _ context: Context, want: Int) -> [Suggestion] {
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
        } else if let fixed = autocorrection(for: typed, after: context.previous, earlier: context.earlier) {
            first = Suggestion(fixed, .correction)
        } else {
            first = Suggestion(typed, .typed)
        }
        result.append(first)
        if first.text != typed { result.append(Suggestion(typed, .typed)) }
        let excluding: Set<String> = [key, words.key(for: first.text)]
        result += completions(underKey: key, after: context, excluding: excluding, limit: max(4, want)).map {
            Suggestion(EnglishTyping.matchCase(of: typed, $0.text), .completion)
        }
        // Too few (a long or unusual word): add the closest real words, so the bar stays full.
        if result.count < want + 1, typed.count >= 2 {
            let shown = Set(result.map { words.key(for: $0.text) })
            let near = words.search(near: key, maxCost: typed.count <= 4 ? 1.0 : 2.0, costs: EnglishTyping.costs)
                .filter { !personal.isBlocked(words.words[$0.index]) && !shown.contains(words.key(for: words.words[$0.index])) }
                .sorted { a, b in
                    let sa = a.cost - 0.15 * log10(Double(words.counts[a.index]) + 1)
                    let sb = b.cost - 0.15 * log10(Double(words.counts[b.index]) + 1)
                    return sa != sb ? sa < sb : a.index < b.index
                }
            result += near.prefix(want + 1 - result.count).map {
                Suggestion(EnglishTyping.matchCase(of: typed, words.words[$0.index]), .correction)
            }
        }
        return result
    }

    /// The fix for an English typo, or nil to leave the word as typed.
    public func autocorrection(for typed: String, after previous: String?, earlier: String? = nil) -> String? {
        let context = Context(previous: previous, earlier: earlier)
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
            let sa = a.cost - 0.1 * log10(Double(words.counts[a.index])) - contextBonus(a.index, context)
            let sb = b.cost - 0.1 * log10(Double(words.counts[b.index])) - contextBonus(b.index, context)
            return sa != sb ? sa < sb : a.index < b.index
        }) else { return nil }
        return EnglishTyping.matchCase(of: typed, words.words[best.index])
    }

    private func contextBonus(_ index: Int, _ context: Context) -> Double {
        guard let previous = context.previous else { return 0 }
        let word = words.words[index]
        if let earlier = context.earlier, triples.count(Self.contextKey(earlier, previous), then: word) > 0 {
            return 0.45
        }
        return pairs.count(previous, then: word) > 0 ? 0.3 : 0
    }

    // MARK: Tamil

    private func tamilSuggestions(_ typed: String, _ context: Context) -> [Suggestion] {
        let matches = TamilPhonetic.matches(for: typed, in: words, completionsPerSpelling: 4, limit: 12)
            .filter { !personal.isBlocked(words.words[$0.index]) }
        let exact = matches.filter(\.isExact)
        let completions = matches.filter { !$0.isExact }
        let literal = TamilPhonetic.transliterate(typed)

        // Within each group, re-rank with your own typing and the previous word.
        func ranked(_ list: [TamilPhonetic.Match]) -> [TamilPhonetic.Match] {
            list.sorted {
                let a = log10($0.score + 1) + score($0.index, after: context) - log10(Double(words.counts[$0.index]) + 1)
                let b = log10($1.score + 1) + score($1.index, after: context) - log10(Double(words.counts[$1.index]) + 1)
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
