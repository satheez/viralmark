import XCTest
@testable import ViralmarkCore

final class WordTrieTests: XCTestCase {
    func sample() -> WordTrie {
        WordData.parseWords("""
        # comment
        London\t500
        hello\t300
        help\t900
        held\t100
        the\t10000
        then\t800
        """, language: .english)
    }

    func testLookupIgnoresCaseForEnglish() {
        let trie = sample()
        XCTAssertEqual(trie.count, 6)
        XCTAssertTrue(trie.contains("london"))
        XCTAssertTrue(trie.contains("LONDON"))
        XCTAssertEqual(trie.words[trie.index(of: "london")!], "London")
        XCTAssertFalse(trie.contains("hel"))
    }

    func testTamilKeysAreExact() {
        let trie = WordData.parseWords("வணக்கம்\t10\n", language: .tamil)
        XCTAssertTrue(trie.contains("வணக்கம்"))
        XCTAssertFalse(trie.lowercasesKeys)
    }

    func testBestCompletionsAreMostFrequentFirst() {
        let trie = sample()
        let node = trie.node(for: "hel")!
        XCTAssertEqual(trie.best(under: node, limit: 3).map { trie.words[$0] }, ["help", "hello", "held"])
        XCTAssertEqual(trie.best(under: trie.node(for: "the")!, limit: 5).map { trie.words[$0] }, ["the", "then"])
    }

    func testInsertingAgainKeepsHigherCount() {
        let trie = sample()
        trie.insert("held", count: 5000)
        XCTAssertEqual(trie.count(of: "held"), 5000)
        XCTAssertEqual(trie.words[trie.best(under: trie.node(for: "hel")!, limit: 1)[0]], "held")
    }

    func testFuzzySearchFindsCloseWords() {
        let trie = sample()
        let hits = trie.search(near: "teh", maxCost: 1, costs: .init()).map { trie.words[$0.index] }
        XCTAssertTrue(hits.contains("the"), "swapped letters count as one edit")
        XCTAssertTrue(trie.search(near: "xyzzy", maxCost: 1, costs: .init()).isEmpty)
    }
}
