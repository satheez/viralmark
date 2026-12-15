import XCTest
@testable import ViralmarkCore

final class ChoicesAndStatsTests: XCTestCase {
    func testPickedWordComesFirstNextTime() {
        let p = TestData.predictor(.english)
        let before = p.suggestions(for: "teh", after: nil, limit: 4)
        XCTAssertEqual(before.first?.text, "the")
        // The user picks "teh" as typed (for example a name).
        p.recordChoice("teh", for: "teh", picked: true)
        let after = p.suggestions(for: "teh", after: nil, limit: 4)
        XCTAssertEqual(after.first, Suggestion("teh", .typed))
        XCTAssertEqual(p.commitText(for: "teh", after: nil), "teh")
    }

    func testPickedTamilWordComesFirst() {
        let p = TestData.predictor(.tamil)
        let list = p.suggestions(for: "vanakkam", after: nil, limit: 4)
        XCTAssertEqual(list.first?.text, "வணக்கம்")
        // Picking the English letters makes them the default for these letters.
        p.recordChoice("vanakkam", for: "vanakkam", picked: true)
        XCTAssertEqual(p.commitText(for: "vanakkam", after: nil), "vanakkam")
    }

    func testUndoMakesTheTypedLettersWin() {
        let p = TestData.predictor(.english)
        p.recordChoice("the", for: "teh", picked: false)
        p.recordChoice("the", for: "teh", picked: false)
        p.undoChoice("the", for: "teh", restored: "teh")
        XCTAssertEqual(p.commitText(for: "teh", after: nil), "teh")
    }

    func testOldLearnedFilesStillLoad() throws {
        let json = #"{"blocked":[],"lowercasesKeys":true,"pairs":{"hi":{"there":2}},"words":{"Satheez":3}}"#
        let model = try JSONDecoder().decode(PersonalWords.self, from: Data(json.utf8))
        XCTAssertEqual(model.count(of: "Satheez"), 3)
        XCTAssertTrue(model.choices.isEmpty)
        let again = try JSONDecoder().decode(PersonalWords.self, from: JSONEncoder().encode(model))
        XCTAssertEqual(again.count(of: "Satheez"), 3)
    }

    func testStatsAddUpByDay() {
        var stats = UsageStats()
        let calendar = Calendar(identifier: .gregorian)
        let today = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        stats.update(on: today) { $0.englishWords += 3; $0.lettersSaved += 5 }
        stats.update(on: yesterday) { $0.tamilWords += 2 }
        XCTAssertEqual(stats.total(lastDays: 1).words, 3)
        XCTAssertEqual(stats.total(lastDays: 7).words, 5)
        XCTAssertEqual(stats.lastDays(7).count, 7)
        XCTAssertEqual(stats.allTime.lettersSaved, 5)
        let decoded = try? JSONDecoder().decode(UsageStats.self, from: JSONEncoder().encode(stats))
        XCTAssertEqual(decoded, stats)
    }
}
