import Foundation
import XCTest
@testable import QuillEditor

final class MarkdownFormattingTests: XCTestCase {
    func testBoldPreservesSurroundingTextAndUnicodeSelection() throws {
        let source = "👋 Before 👩🏽‍💻 Żółć after"
        let selection = (source as NSString).range(of: "👩🏽‍💻 Żółć")
        let edit = try XCTUnwrap(MarkdownFormat.bold.edit(in: source, selection: selection))
        XCTAssertEqual(apply(edit, to: source), "👋 Before **👩🏽‍💻 Żółć** after")
        XCTAssertEqual(edit.selection, NSRange(location: selection.location + 2, length: selection.length))
    }

    func testItalicWrapsOnlyTheSelectedWord() throws {
        let source = "First café last"
        let selection = (source as NSString).range(of: "café")
        let edit = try XCTUnwrap(MarkdownFormat.italic.edit(in: source, selection: selection))
        XCTAssertEqual(apply(edit, to: source), "First *café* last")
        XCTAssertEqual(edit.selection, NSRange(location: selection.location + 1, length: selection.length))
    }

    func testEmptySelectionPlacesTheCaretBetweenMarkers() throws {
        let selection = NSRange(location: 6, length: 0)
        let bold = try XCTUnwrap(MarkdownFormat.bold.edit(in: "Hello ", selection: selection))
        XCTAssertEqual(apply(bold, to: "Hello "), "Hello ****")
        XCTAssertEqual(bold.selection, NSRange(location: 8, length: 0))
        let italic = try XCTUnwrap(MarkdownFormat.italic.edit(in: "Hello ", selection: selection))
        XCTAssertEqual(apply(italic, to: "Hello "), "Hello **")
        XCTAssertEqual(italic.selection, NSRange(location: 7, length: 0))
    }

    func testLinksSelectTheURLAfterAnEmptyOrUnicodeLabel() throws {
        for label in ["", "👩🏽‍💻 Żółć"] {
            let source = "Before " + label
            let selection = NSRange(location: 7, length: label.utf16.count)
            let edit = try XCTUnwrap(MarkdownFormat.link.edit(in: source, selection: selection))
            let result = apply(edit, to: source)
            XCTAssertEqual(result, "Before [\(label.isEmpty ? "link text" : label)](https://)")
            XCTAssertEqual((result as NSString).substring(with: edit.selection), "https://")
        }
    }

    func testInvalidSelectionsAreRejected() {
        for selection in [NSRange(location: NSNotFound, length: 0), NSRange(location: 5, length: 0), NSRange(location: 0, length: 5)] {
            XCTAssertNil(MarkdownFormat.bold.edit(in: "text", selection: selection))
        }
        XCTAssertNil(MarkdownFormat.bold.edit(in: "👩", selection: NSRange(location: 1, length: 0)))
    }

    func testCombiningMarksStayWithTheirLetter() throws {
        let source = "cafe\u{301}"
        let edit = try XCTUnwrap(MarkdownFormat.italic.edit(in: source, selection: NSRange(location: 0, length: source.utf16.count)))
        XCTAssertEqual(apply(edit, to: source), "*cafe\u{301}*")
        XCTAssertNil(MarkdownFormat.bold.edit(in: source, selection: NSRange(location: 0, length: 4)))
    }

    private func apply(_ edit: MarkdownEdit, to source: String) -> String {
        (source as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }
}
