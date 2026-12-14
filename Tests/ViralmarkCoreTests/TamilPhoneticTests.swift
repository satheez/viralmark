import XCTest
@testable import ViralmarkCore

final class TamilPhoneticTests: XCTestCase {
    static let words = TestData.freshWords(.tamil)

    func top(_ roman: String) -> String? {
        let w = Self.words
        return TamilPhonetic.matches(for: roman, in: w).first.map { w.words[$0.index] }
    }

    func testPlainTransliteration() {
        XCTAssertEqual(TamilPhonetic.transliterate("amma"), "அம்ம")
        XCTAssertEqual(TamilPhonetic.transliterate("thamizh"), "தமிழ்")
        XCTAssertEqual(TamilPhonetic.transliterate("kaatru"), "காற்று")
        XCTAssertEqual(TamilPhonetic.transliterate("endru"), "என்று")
        XCTAssertEqual(TamilPhonetic.transliterate("nandri"), "நன்றி", "a word never starts with ன")
        XCTAssertEqual(TamilPhonetic.transliterate("naan"), "நான்")
        XCTAssertEqual(TamilPhonetic.transliterate("ezhuthu"), "எழுது")
        XCTAssertEqual(TamilPhonetic.transliterate("pazham"), "பழம்")
    }

    func testWordListPicksTheRightLetters() {
        XCTAssertEqual(top("vanakkam"), "வணக்கம்")   // n is ண here
        XCTAssertEqual(top("tamil"), "தமிழ்")        // t is த, l is ழ
        XCTAssertEqual(top("aval"), "அவள்")          // l is ள
        XCTAssertEqual(top("nalla"), "நல்ல")
        XCTAssertEqual(top("saappitten"), "சாப்பிட்டேன்") // e is ே
        XCTAssertEqual(top("pesa"), "பேச")
        XCTAssertEqual(top("engal"), "எங்கள்")
    }

    func testExactWordComesBeforeLongerWords() {
        XCTAssertEqual(top("sollu"), "சொல்லு")
        XCTAssertEqual(top("irukku"), "இருக்கு")
        XCTAssertEqual(top("ezhuthu"), "எழுது")
    }

    func testCompletionsWhileStillTyping() {
        let w = Self.words
        let found = TamilPhonetic.matches(for: "vanakk", in: w).map { w.words[$0.index] }
        XCTAssertTrue(found.contains("வணக்கம்"), "\(found)")
    }

    func testFinalAIsLongWhenTheWordListSaysSo() {
        XCTAssertEqual(top("amma"), "அம்மா")
        XCTAssertEqual(top("appa"), "அப்பா")
        XCTAssertEqual(top("nalla"), "நல்ல")   // stays short: நல்ல is far more common than நல்லா
        XCTAssertEqual(top("enna"), "என்ன")
    }

    func testCapitalAtStartOfSentence() {
        XCTAssertEqual(top("Vanakkam"), "வணக்கம்")
        XCTAssertEqual(top("Amma"), "அம்மா")
    }
}
