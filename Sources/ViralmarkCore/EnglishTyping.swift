import Foundation

/// English-specific rules: how likely each kind of typo is, contractions typed without the
/// apostrophe, and short forms that should never be "corrected".
public enum EnglishTyping {
    static let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    /// Key positions on a QWERTY keyboard (row, column with each row shifted half a key).
    static let positions: [UInt32: (row: Double, col: Double)] = {
        var map: [UInt32: (Double, Double)] = [:]
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.unicodeScalars.enumerated() {
                map[ch.value] = (Double(r), Double(c) + 0.5 * Double(r))
            }
        }
        return map
    }()

    static func areNeighbours(_ a: UInt32, _ b: UInt32) -> Bool {
        guard let p = positions[a], let q = positions[b] else { return false }
        return abs(p.row - q.row) <= 1 && abs(p.col - q.col) <= 1.0
    }

    static let apostrophe = UInt32(("'" as Unicode.Scalar).value)
    static let h = UInt32(("h" as Unicode.Scalar).value)
    static let hFollows: Set<UInt32> = Set("wcst".unicodeScalars.map(\.value))

    /// Typo costs tuned on common English mistakes (see prototype/english_autocorrect.py).
    public static let costs = WordTrie.EditCosts(
        substitute: { typed, expected in
            if typed == expected { return 0 }
            return areNeighbours(typed, expected) ? 0.6 : 1.0
        },
        missing: { expected, previous in
            if expected == apostrophe { return 0.4 }                 // dont -> don't
            if let previous, expected == previous { return 0.35 }    // helo -> hello
            if expected == h, let previous, hFollows.contains(previous) { return 0.6 } // wich -> which
            return 1.0
        },
        extra: { _ in 1.0 },
        swap: 0.6                                                    // teh -> the
    )

    /// Contractions people type without the apostrophe. Words that are also ordinary words
    /// ("were", "well", "its", "ill", "id", "lets", "hell", "shell", "wed") are left out.
    public static let contractions: [String: String] = {
        let list = ["I'm", "I've", "I'll", "I'd", "can't", "won't", "don't", "doesn't", "didn't",
                    "isn't", "aren't", "wasn't", "weren't", "hasn't", "haven't", "hadn't", "couldn't",
                    "wouldn't", "shouldn't", "mustn't", "you're", "you've", "you'll", "they're",
                    "they've", "they'll", "we've", "that's", "what's", "there's", "here's", "who's",
                    "it'll", "he's", "she's"]
        let risky: Set<String> = ["ill", "id", "hes", "shes", "were", "well", "its", "lets", "wed", "shell", "hell"]
        var map: [String: String] = [:]
        for word in list {
            let typed = word.replacingOccurrences(of: "'", with: "").lowercased()
            if !risky.contains(typed) { map[typed] = word }
        }
        return map
    }()

    /// Short forms people type on purpose.
    public static let leaveAlone: Set<String> = [
        "pls", "plz", "thx", "ty", "np", "idk", "tbh", "imo", "btw", "lol", "ok", "brb", "asap", "omg", "ya",
    ]

    /// Matches the capital letters the user typed: "Teh" -> "The", "TEH" -> "THE". Names keep
    /// their capital ("london" -> "London") and "I" stays a capital.
    public static func matchCase(of typed: String, _ word: String) -> String {
        guard let first = typed.first else { return word }
        if typed.count > 1, typed == typed.uppercased(), typed != typed.lowercased() {
            return word.uppercased()
        }
        if first.isUppercase, let w = word.first, w.isLowercase {
            return w.uppercased() + word.dropFirst()
        }
        return word
    }

    /// True if the dictionary spelling is a name or "I" (capital first letter, rest lower case),
    /// whose capital should be applied even if the user typed it in lower case.
    static func isCapitalisedName(_ word: String) -> Bool {
        guard let first = word.first, first.isUppercase else { return false }
        let rest = word.dropFirst()
        return rest.isEmpty ? word == "I" : rest == rest.lowercased() || rest.hasPrefix("'")
    }
}
