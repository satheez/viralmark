import Foundation

/// Tamil phonetic typing ("Tanglish"): type `vanakkam`, get வணக்கம்.
///
/// Roman letters are split into sounds (`th`, `aa`, `zh`, …). Many sounds can be written more than
/// one way in Tamil (`n` is ந, ன or ண; `l` is ல, ள or ழ), so instead of guessing one spelling,
/// every possible spelling is walked through the word list at once, and real words win. Spellings
/// that use a less usual letter for a sound are ranked a little lower.
public enum TamilPhonetic {
    static let pulli = "\u{0BCD}"

    /// Vowel sounds: (letter at the start of a word or after a vowel, sign after a consonant).
    /// An empty sign is the inherent "a".
    static let vowels: [String: [(letter: String, sign: String)]] = [
        "a": [("அ", "")],
        "aa": [("ஆ", "ா")], "A": [("ஆ", "ா")],
        "i": [("இ", "ி")],
        "ii": [("ஈ", "ீ")], "I": [("ஈ", "ீ")],
        "ee": [("ஈ", "ீ"), ("ஏ", "ே")],
        "u": [("உ", "ு")],
        "uu": [("ஊ", "ூ")], "U": [("ஊ", "ூ")],
        "oo": [("ஊ", "ூ"), ("ஓ", "ோ")],
        "e": [("எ", "ெ"), ("ஏ", "ே")],
        "E": [("ஏ", "ே")],
        "ai": [("ஐ", "ை")],
        "o": [("ஒ", "ொ"), ("ஓ", "ோ")],
        "O": [("ஓ", "ோ")],
        "au": [("ஔ", "ௌ")],
    ]

    /// Consonant sounds: the usual Tamil letter first, then other ways to write the sound.
    /// A cluster such as ங்க takes the vowel on its last letter.
    static let consonants: [String: [String]] = [
        "k": ["க"], "g": ["க"], "q": ["க"],
        "c": ["ச"], "ch": ["ச"], "s": ["ச", "ஸ"], "S": ["ஸ"],
        "j": ["ஜ", "ச"],
        "sh": ["ஷ"], "h": ["ஹ"],
        "t": ["ட", "த"], "T": ["ட"],
        "th": ["த"], "dh": ["த"], "d": ["ட", "த"], "D": ["ட"],
        "n": ["ன", "ந", "ண"], "N": ["ண"], "nh": ["ந"], "w": ["வ", "ந"],
        "ng": ["ங்க", "ங"], "nj": ["ஞ்ச", "ஞ"], "gn": ["ஞ"],
        "p": ["ப"], "b": ["ப"], "f": ["ஃப"],
        "m": ["ம"], "y": ["ய"],
        "r": ["ர", "ற"], "R": ["ற"],
        "l": ["ல", "ள", "ழ"], "L": ["ள"], "zh": ["ழ"], "z": ["ழ"],
        "v": ["வ"],
        "x": ["க்ஸ"],
        "tr": ["ற்ற", "ட்ர", "த்ர"], "ndr": ["ன்ற", "ந்த்ர"],
    ]

    /// Letters that do not begin a Tamil word.
    static let neverFirst: Set<Character> = ["ன", "ண", "ற", "ழ", "ள", "ங", "ஞ"]

    /// Each non-usual choice multiplies a spelling's score by this.
    static let alternativePenalty = 0.15
    /// A final `a` may also be ா ("amma" is usually அம்மா), but less often than not.
    static let finalLongAWeight = 0.4

    enum Token: Equatable {
        case vowel(String)
        case consonant(String)
        case other(String)
    }

    static let keysLongestFirst: [String] = (Array(vowels.keys) + Array(consonants.keys))
        .sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }

    /// Splits roman text into sounds, longest match first. Unknown characters pass through.
    static func tokenize(_ roman: String) -> [Token] {
        var tokens: [Token] = []
        var rest = Substring(roman)
        outer: while !rest.isEmpty {
            for key in keysLongestFirst where rest.hasPrefix(key) {
                tokens.append(vowels[key] != nil ? .vowel(key) : .consonant(key))
                rest = rest.dropFirst(key.count)
                continue outer
            }
            // An unknown capital (from Shift or Caps Lock) is read as the small letter.
            if let ch = rest.first, ch.isUppercase {
                let lower = String(ch).lowercased()
                if vowels[lower] != nil { tokens.append(.vowel(lower)); rest = rest.dropFirst(); continue }
                if consonants[lower] != nil { tokens.append(.consonant(lower)); rest = rest.dropFirst(); continue }
            }
            tokens.append(.other(String(rest.first!)))
            rest = rest.dropFirst()
        }
        return tokens
    }

    /// Options for a vowel or consonant sound. A capital that has its own meaning (A, N, L, …)
    /// also offers the small letter's options, as alternatives, since people capitalise the
    /// first letter of a sentence.
    private static func vowelOptions(_ key: String) -> [(letter: String, sign: String)] {
        var options = vowels[key] ?? []
        if key.count == 1, key.first!.isUppercase, let lower = vowels[key.lowercased()] {
            options += lower.filter { l in !options.contains { $0.letter == l.letter } }
        }
        return options
    }

    private static func consonantOptions(_ key: String) -> [String] {
        var options = consonants[key] ?? []
        if key.count == 1, key.first!.isUppercase, let lower = consonants[key.lowercased()] {
            options += lower.filter { !options.contains($0) }
        }
        return options
    }

    /// One step of a spelling: the Tamil text and how likely this way of writing it is
    /// (1 for the usual letter, less for other choices).
    struct Piece {
        let text: String
        let weight: Double
        init(text: String, alternatives: Int, extra: Double = 1) {
            self.text = text
            self.weight = pow(TamilPhonetic.alternativePenalty, Double(alternatives)) * extra
        }
    }

    /// For each sound, every way to write it. When `stillTyping` is true the last consonant may
    /// also be left without a pulli, so that `vanakk` can match the start of வணக்கம்.
    static func pieces(_ tokens: [Token], stillTyping: Bool) -> [[Piece]] {
        var result: [[Piece]] = []
        for (i, token) in tokens.enumerated() {
            let next: Token? = i + 1 < tokens.count ? tokens[i + 1] : nil
            let previous: Token? = i > 0 ? tokens[i - 1] : nil
            let isFirst = result.isEmpty
            switch token {
            case .vowel(let key):
                if case .consonant = previous { continue } // joined to the consonant
                result.append(vowelOptions(key).enumerated().map { Piece(text: $0.element.letter, alternatives: $0.offset) })
            case .consonant(let key):
                var options: [Piece] = []
                var consonantChoices = consonantOptions(key).enumerated().map { (offset: $0.offset, text: $0.element) }
                let allowedFirst = consonantChoices.filter { !neverFirst.contains($0.text.first!) }
                if isFirst && !allowedFirst.isEmpty {
                    consonantChoices = allowedFirst
                    // Re-rank what is left: the first remaining choice is now the usual one.
                    consonantChoices = consonantChoices.enumerated().map { (offset: $0.offset, text: $0.element.text) }
                }
                for choice in consonantChoices {
                    if case .vowel(let v)? = next {
                        for (b, vowel) in vowelOptions(v).enumerated() {
                            options.append(Piece(text: choice.text + vowel.sign, alternatives: choice.offset + b))
                        }
                        if v == "a" && i + 2 == tokens.count {
                            options.append(Piece(text: choice.text + "ா", alternatives: choice.offset, extra: finalLongAWeight))
                        }
                    } else {
                        options.append(Piece(text: choice.text + pulli, alternatives: choice.offset))
                        if next == nil && stillTyping {
                            options.append(Piece(text: choice.text, alternatives: choice.offset))
                        }
                    }
                }
                if !options.isEmpty { result.append(options) }
            case .other(let s):
                result.append([Piece(text: s, alternatives: 0)])
            }
        }
        return result
    }

    /// The plain transliteration using the usual letter for each sound (for names and words
    /// that are not in the word list).
    public static func transliterate(_ roman: String) -> String {
        pieces(tokenize(roman), stillTyping: false).map { $0.first?.text ?? "" }.joined()
    }

    /// A real word that the roman text could spell.
    public struct Match: Equatable {
        public let index: Int       // index into the trie's words
        public let score: Double
        public let isExact: Bool    // the whole word was typed (not a completion)
    }

    /// Words the roman text could be (exact spellings) or could be the start of (completions),
    /// exact ones first, each group best first.
    public static func matches(for roman: String, in trie: WordTrie, completionsPerSpelling: Int = 3,
                               limit: Int = 8) -> [Match] {
        let all = pieces(tokenize(roman), stillTyping: true)
        guard !all.isEmpty else { return [] }
        var exact: [Int: Double] = [:]
        var completions: [Int: Double] = [:]
        var visited = 0

        func walk(_ i: Int, _ node: Int32, _ weight: Double) {
            visited += 1
            if visited > 20_000 { return } // safety net for very long, odd input
            if i == all.count {
                if let w = trie.word(at: node) {
                    exact[w] = max(exact[w] ?? 0, Double(trie.counts[w]) * weight)
                }
                for w in trie.best(under: node, limit: completionsPerSpelling) {
                    completions[w] = max(completions[w] ?? 0, Double(trie.counts[w]) * weight)
                }
                return
            }
            for piece in all[i] {
                guard let next = trie.node(for: piece.text, from: node) else { continue }
                walk(i + 1, next, weight * piece.weight)
            }
        }
        walk(0, 0, 1)

        let exactSorted = exact.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { Match(index: $0.key, score: $0.value, isExact: true) }
        let exactSet = Set(exact.keys)
        let completionSorted = completions.filter { !exactSet.contains($0.key) }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { Match(index: $0.key, score: $0.value, isExact: false) }
        return Array((exactSorted + completionSorted).prefix(limit))
    }
}
