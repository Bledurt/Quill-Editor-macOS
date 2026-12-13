import XCTest
import QuillEditorCore

final class ModelsTests: XCTestCase {
    func testTitleUsesTheFirstNonblankMarkdownHeadingWithoutChangingTheBody() {
        let body = "\n \t\n## Żółć 👩🏽‍💻\n\nA paragraph."
        let sheet = Sheet(body: body)
        XCTAssertEqual(sheet.title, "Żółć 👩🏽‍💻")
        XCTAssertEqual(sheet.body, body)
        XCTAssertEqual(TextMetrics.title("#hashtag"), "#hashtag")
    }

    func testBlankSheetsHaveAnUntitledTitleAndNoPreview() {
        let sheet = Sheet(body: "\n \t\n")
        XCTAssertEqual(sheet.title, "Untitled")
        XCTAssertEqual(sheet.preview, "")
        XCTAssertEqual(sheet.wordCount, 0)
    }

    func testPreviewSkipsTheTitleAndBlankLines() {
        let body = "# Chapter\n\nFirst paragraph.\n\nSecond line.\n"
        let sheet = Sheet(body: body)
        XCTAssertEqual(sheet.preview, "First paragraph. Second line.")
        XCTAssertEqual(sheet.wordCount, 5)
        XCTAssertEqual(sheet.body, body)
    }

    func testTitlesAndPreviewsLimitWholeUnicodeCharacters() {
        let title = String(repeating: "👩🏽‍💻", count: 130)
        let paragraph = String(repeating: "e\u{301}", count: 230)
        let body = "# \(title)\n\n\(paragraph)"
        let sheet = Sheet(body: body)
        XCTAssertEqual(sheet.title, String(title.prefix(120)))
        XCTAssertEqual(sheet.preview, String(paragraph.prefix(220)))
        XCTAssertEqual(sheet.body, body)
    }
}
