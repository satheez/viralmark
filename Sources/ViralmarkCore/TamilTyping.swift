import Foundation

/// Typo costs for Tamil text: the letter mix-ups Tamil writers make most often are cheap, so
/// "வனகம்" (from typing `vanakam`) still finds வணக்கம்.
public enum TamilTyping {
    static func v(_ s: String) -> UInt32 { s.unicodeScalars.first!.value }

    /// Letters often confused with each other.
    static let groups: [Set<UInt32>] = [
        ["ல", "ள", "ழ"], ["ந", "ன", "ண"], ["ர", "ற"], ["ட", "த"], ["ச", "ஸ", "ஷ"], ["க", "ஹ"],
    ].map { Set($0.map(v)) }

    /// Short and long vowels, as signs and as letters. The empty sign (inherent a) is handled as
    /// a missing/extra ா.
    static let vowelPairs: [Set<UInt32>] = [
        ["ி", "ீ"], ["ு", "ூ"], ["ெ", "ே"], ["ொ", "ோ"], ["இ", "ஈ"], ["உ", "ஊ"], ["எ", "ஏ"], ["ஒ", "ஓ"], ["அ", "ஆ"],
    ].map { Set($0.map(v)) }

    static let pulli = v("்")
    static let aa = v("ா")

    static func related(_ a: UInt32, _ b: UInt32) -> Bool {
        groups.contains { $0.contains(a) && $0.contains(b) } || vowelPairs.contains { $0.contains(a) && $0.contains(b) }
    }

    public static let costs = WordTrie.EditCosts(
        substitute: { typed, expected in
            if typed == expected { return 0 }
            return related(typed, expected) ? 0.3 : 1.0
        },
        missing: { expected, previous in
            if expected == pulli || expected == aa { return 0.3 }   // missed a pulli or a long a
            if previous == pulli { return 0.35 }                     // missed a doubled consonant: பகம் -> பக்கம்
            return 1.0
        },
        extra: { typed in
            (typed == pulli || typed == aa) ? 0.3 : 1.0
        },
        swap: 1.0
    )
}
