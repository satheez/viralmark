import XCTest
@testable import ViralmarkCore

final class EnglishPredictorTests: XCTestCase {
    func testAutocorrectsCommonTypos() {
        let p = TestData.predictor(.english)
        let cases = [
            "teh": "the", "recieve": "receive", "becuase": "because", "thier": "their",
            "adn": "and", "untill": "until", "definately": "definitely", "seperate": "separate",
            "wich": "which", "waht": "what", "jsut": "just", "helo": "hello", "goign": "going",
            "dont": "don't", "im": "I'm", "cant": "can't", "wont": "won't", "youre": "you're", "Teh": "The",
        ]
        for (typed, expected) in cases {
            XCTAssertEqual(p.commitText(for: typed, after: nil), expected, typed)
        }
    }

    func testLeavesRealWordsAndShortFormsAlone() {
        let p = TestData.predictor(.english)
        for word in ["form", "the", "were", "well", "its", "lets", "pls", "ok", "iPhone", "h2o", "a"] {
            XCTAssertEqual(p.commitText(for: word, after: nil), word, word)
        }
    }

    func testFixesCapitalOfNames() {
        let p = TestData.predictor(.english)
        XCTAssertEqual(p.commitText(for: "london", after: nil), "London")
        XCTAssertEqual(p.commitText(for: "i", after: nil), "I")
    }

    func testTypedWordStaysAvailableWhenCorrected() {
        let p = TestData.predictor(.english)
        let s = p.suggestions(for: "teh", after: nil, limit: 3)
        XCTAssertEqual(s.first, Suggestion("the", .correction))
        XCTAssertTrue(s.contains(Suggestion("teh", .typed)))
    }

    func testCompletionsWhileTyping() {
        let p = TestData.predictor(.english)
        let s = p.suggestions(for: "becau", after: nil, limit: 3).map(\.text)
        XCTAssertTrue(s.contains("because"), "\(s)")
        XCTAssertEqual(p.inlineCompletion(for: "becau", after: nil), "because")
        XCTAssertEqual(p.inlineCompletion(for: "Becau", after: nil), "Because")
    }

    func testNextWordFromPairs() {
        let p = TestData.predictor(.english, pairs: "thank\tyou\t900\nthank\tgod\t50\n")
        XCTAssertEqual(p.predictions(after: "Thank", limit: 2).map(\.text), ["you", "god"])
        XCTAssertEqual(p.suggestions(for: "", after: "thank", limit: 1).first?.text, "you")
    }

    func testLearnsYourWordsAndPairs() {
        let p = TestData.predictor(.english)
        p.learn("Satheez", after: "hi")
        XCTAssertEqual(p.commitText(for: "Satheez", after: nil), "Satheez", "learned words are never corrected")
        XCTAssertTrue(p.suggestions(for: "Sath", after: nil, limit: 3).map(\.text).contains("Satheez"))
        XCTAssertEqual(p.predictions(after: "hi", limit: 1).first?.text, "Satheez")
    }

    func testAutocorrectCanBeTurnedOff() {
        let p = TestData.predictor(.english)
        p.autocorrectEnabled = false
        XCTAssertEqual(p.commitText(for: "teh", after: nil), "teh")
    }

    func testForgottenWordsAreNotSuggested() {
        let p = TestData.predictor(.english)
        p.personal.forget("because")
        XCTAssertFalse(p.suggestions(for: "becau", after: nil, limit: 5).map(\.text).contains("because"))
    }
}

final class TamilPredictorTests: XCTestCase {
    func testSpaceTypesTheBestWord() {
        let p = TestData.predictor(.tamil)
        XCTAssertEqual(p.commitText(for: "vanakkam", after: nil), "வணக்கம்")
        XCTAssertEqual(p.composingText(for: "vanakkam"), "வணக்கம்")
        XCTAssertEqual(p.commitText(for: "nandri", after: nil), "நன்றி")
    }

    func testFixesMissedDoubleLetter() {
        let p = TestData.predictor(.tamil)
        XCTAssertEqual(p.commitText(for: "vanakam", after: nil), "வணக்கம்")
    }

    func testUnknownWordKeepsItsTransliteration() {
        let p = TestData.predictor(.tamil)
        let s = p.suggestions(for: "zqzq", after: nil, limit: 3)
        XCTAssertTrue(s.contains { $0.kind == .transliteration }, "\(s)")
    }

    func testLearnedTamilWordIsOffered() {
        let p = TestData.predictor(.tamil)
        let name = TamilPhonetic.transliterate("sathees")
        p.learn(name, after: nil)
        XCTAssertEqual(p.commitText(for: "sathees", after: nil), name)
    }

    func testTamilNextWord() {
        let p = TestData.predictor(.tamil, pairs: "நான்\tநன்றாக\t40\n")
        XCTAssertEqual(p.predictions(after: "நான்", limit: 1).first?.text, "நன்றாக")
    }
}

final class PersonalWordsTests: XCTestCase {
    func testSavesAndLoads() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("en.json")
        let model = PersonalWords(lowercasesKeys: true)
        model.learn("Viralmark", after: "use")
        model.forget("spam")
        try model.save(to: url)
        let loaded = PersonalWords.load(from: url, lowercasesKeys: true)
        XCTAssertEqual(loaded.count(of: "viralmark"), 1)
        XCTAssertEqual(loaded.following("Use").first?.word, "Viralmark")
        XCTAssertTrue(loaded.isBlocked("SPAM"))
    }

    func testDoesNotLearnNumbersOrLongJunk() {
        let model = PersonalWords(lowercasesKeys: true)
        model.learn("12345", after: nil)
        model.learn(String(repeating: "a", count: 60), after: nil)
        model.learn("me@example.com", after: nil)
        XCTAssertTrue(model.words.isEmpty)
    }
}
