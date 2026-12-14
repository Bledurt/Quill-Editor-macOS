import AppKit
import SwiftUI
import XCTest
@testable import QuillEditor

final class MarkdownEditorTests: XCTestCase {
    @MainActor func testNativeEditsUpdateTheDocumentAndFontChangesPreserveTextAndUndo() throws {
        let source = "# Żółć 👩🏽‍💻\n\ncafe\u{301} -- **literal**"
        let editor = EditorHarness(text: source)
        defer { editor.close() }
        let view = try editor.waitForUpdate(text: source, fontSize: 18)
        let undo = try XCTUnwrap(view.undoManager)
        let range = (source as NSString).range(of: "Żółć")
        editor.replaceText(in: view, range: range, with: "café")
        let expected = source.replacingOccurrences(of: "Żółć", with: "café")
        XCTAssertEqual(editor.buffer.text, expected)
        XCTAssertTrue(undo.canUndo)
        let selection = view.selectedRange()

        editor.show(fontSize: 24)
        let updatedView = try editor.waitForUpdate(text: expected, fontSize: 24)
        XCTAssertTrue(updatedView === view)
        XCTAssertEqual(updatedView.string, expected)
        XCTAssertEqual(updatedView.selectedRange(), selection)
        XCTAssertTrue(undo.canUndo, "Changing the writing font must preserve editing history.")
    }

    @MainActor func testReloadingTextClearsUndoForTheOldContents() throws {
        let editor = EditorHarness(text: "original")
        defer { editor.close() }
        let view = try editor.waitForUpdate(text: "original", fontSize: 18)
        let undo = try XCTUnwrap(view.undoManager)
        editor.replaceText(in: view, range: NSRange(location: 0, length: 8), with: "edited")
        XCTAssertEqual(editor.buffer.text, "edited")
        XCTAssertTrue(undo.canUndo)

        editor.buffer.text = "reloaded"
        editor.show(fontSize: 18)
        _ = try editor.waitForUpdate(text: "reloaded", fontSize: 18)
        XCTAssertFalse(undo.canUndo)
        XCTAssertEqual(editor.buffer.text, "reloaded")
    }

    @MainActor func testSwitchingSheetsWithMatchingBodiesClearsUndo() throws {
        let editor = EditorHarness(text: "original")
        defer { editor.close() }
        let first = UUID()
        let second = UUID()
        editor.show(fontSize: 18, contentID: first)
        let view = try editor.waitForUpdate(text: "original", fontSize: 18, contentID: first)
        let undo = try XCTUnwrap(view.undoManager)
        editor.replaceText(in: view, range: NSRange(location: 0, length: 8), with: "matching")
        XCTAssertTrue(undo.canUndo)
        editor.show(fontSize: 18, contentID: second)
        let updated = try editor.waitForUpdate(text: "matching", fontSize: 18, contentID: second)
        XCTAssertTrue(updated === view)
        XCTAssertFalse(undo.canUndo)
        XCTAssertEqual(updated.selectedRange(), NSRange(location: 0, length: 0))
    }

    @MainActor func testReloadingCanonicalEquivalentsUpdatesTheExactSourceBytes() throws {
        let editor = EditorHarness(text: "café")
        defer { editor.close() }
        _ = try editor.waitForUpdate(text: "café", fontSize: 18)
        let body = "cafe\u{301}"
        editor.buffer.text = body
        editor.show(fontSize: 18)
        let view = try editor.waitForUpdate(text: body, fontSize: 18)
        XCTAssertEqual(Array(view.string.utf8), Array(body.utf8))
    }
}

@MainActor private final class TextBuffer {
    var text: String
    init(_ text: String) { self.text = text }
}

@MainActor private final class EditorHarness {
    let buffer: TextBuffer
    private let host: NSHostingView<MarkdownEditor>
    private let window: NSWindow

    init(text: String) {
        _ = NSApplication.shared
        buffer = TextBuffer(text)
        host = NSHostingView(rootView: Self.editor(buffer: buffer, fontSize: 18))
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
    }

    func show(fontSize: Double, contentID: UUID? = nil) {
        host.rootView = Self.editor(buffer: buffer, fontSize: fontSize, contentID: contentID)
    }

    func waitForUpdate(text: String, fontSize: CGFloat, contentID: UUID? = nil) throws -> NSTextView {
        let deadline = Date().addingTimeInterval(2)
        repeat {
            host.layoutSubtreeIfNeeded()
            if let view = findTextView(in: host), view.string.utf8.elementsEqual(text.utf8), view.font?.pointSize == fontSize,
               let coordinator = view.delegate as? MarkdownEditor.Coordinator, coordinator.contentID == contentID {
                window.makeFirstResponder(view)
                return view
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        } while Date() < deadline
        return try XCTUnwrap(nil as NSTextView?, "The native editor did not update.")
    }

    func replaceText(in view: NSTextView, range: NSRange, with text: String) {
        let undo = view.undoManager
        undo?.groupsByEvent = false
        undo?.beginUndoGrouping()
        view.insertText(text, replacementRange: range)
        view.breakUndoCoalescing()
        undo?.endUndoGrouping()
    }

    func close() { window.close() }

    private static func editor(buffer: TextBuffer, fontSize: Double, contentID: UUID? = nil) -> MarkdownEditor {
        MarkdownEditor(text: Binding(get: { buffer.text }, set: { buffer.text = $0 }), fontName: "System", fontSize: fontSize, contentID: contentID, command: .constant(nil))
    }

    private func findTextView(in root: NSView) -> NSTextView? {
        if let view = root as? NSTextView { return view }
        return root.subviews.lazy.compactMap { self.findTextView(in: $0) }.first
    }
}
