import XCTest
@testable import QuillEditor

final class TextMetricsTests: XCTestCase {
    func testEmptyTextAndFormattingDoNotCountAsWords() {
        XCTAssertEqual(TextMetrics.wordCount(""), 0)
        XCTAssertEqual(TextMetrics.wordCount(" \n\t "), 0)
        XCTAssertEqual(TextMetrics.wordCount("# ** _ --- []() `...` 👋 👩🏽‍💻"), 0)
    }

    func testMarkdownCountsWordsWithoutFormattingMarkers() {
        let text = "# A title\n\n**Hello**, *world*! `code`\n- Another line."
        XCTAssertEqual(TextMetrics.wordCount(text), 7)
    }

    func testContractionsHyphenatedWordsAndNumbers() {
        XCTAssertEqual(TextMetrics.wordCount("Don't re-count well-being l’été 2026"), 5)
    }

    func testUnicodeLettersAndCombiningMarks() {
        XCTAssertEqual(TextMetrics.wordCount("Żółć café Ελληνικά 日本語 👩🏽‍💻"), 4)
        XCTAssertEqual(TextMetrics.wordCount("café naïve"), 2)
        XCTAssertEqual(TextMetrics.wordCount("cafe\u{301} nai\u{308}ve"), 2)
        XCTAssertEqual(TextMetrics.wordCount("\u{10400} alphabet"), 2)
    }
}
