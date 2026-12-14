import Foundation
@testable import ViralmarkCore

/// Loads the real bundled word lists once for all tests.
enum TestData {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func dataURL(_ language: Language, _ file: String) -> URL {
        repo.appendingPathComponent("Resources/Data/\(language.rawValue)/\(file)")
    }

    static func freshWords(_ language: Language) -> WordTrie {
        // A fresh trie per test, because learning adds words to it.
        try! WordData.loadWords(from: dataURL(language, "words.tsv"), language: language)
    }

    static func predictor(_ language: Language, pairs: String? = nil, triples: String? = nil) -> Predictor {
        let table = pairs.map { WordData.parsePairs($0, language: language) }
        let table2 = triples.map { WordData.parsePairs($0, language: language) }
        return Predictor(language: language, words: freshWords(language), pairs: table, triples: table2)
    }
}
