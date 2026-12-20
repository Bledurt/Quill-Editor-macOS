import AppKit
import SwiftUI

struct EditorCommand {
    enum Kind { case find, format(MarkdownFormat) }
    let id = UUID()
    let kind: Kind
}

@MainActor struct MarkdownEditor: NSViewRepresentable {
    @Binding var text: String
    var fontName: String
    var fontSize: Double
    var contentID: UUID? = nil
    var isEditable = true
    @Binding var command: EditorCommand?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        let view = NSTextView(frame: .zero)
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.isContinuousSpellCheckingEnabled = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        view.textContainerInset = NSSize(width: 24, height: 24)
        view.setAccessibilityLabel("Markdown source")
        view.delegate = context.coordinator
        scroll.documentView = view
        context.coordinator.textView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let view = coordinator.textView else { return }
        view.isEditable = isEditable
        let switched = coordinator.contentID != contentID
        coordinator.contentID = contentID
        let textChanged = !view.string.utf8.elementsEqual(text.utf8)
        if textChanged {
            let selection = view.selectedRange()
            coordinator.updating = true
            view.string = text
            view.undoManager?.removeAllActions()
            let location = min(selection.location, view.string.utf16.count)
            view.setSelectedRange(NSRange(location: location, length: min(selection.length, view.string.utf16.count - location)))
            coordinator.updating = false
        }
        if switched {
            view.breakUndoCoalescing()
            view.undoManager?.removeAllActions()
            view.setSelectedRange(NSRange(location: 0, length: 0))
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        let font = editorFont()
        if view.font != font { view.font = font }
        view.backgroundColor = .textBackgroundColor
        view.textColor = .textColor
        view.insertionPointColor = .textColor

        if let command, coordinator.handledCommand != command.id {
            coordinator.handledCommand = command.id
            let requestedContentID = contentID
            DispatchQueue.main.async {
                guard coordinator.parent.command?.id == command.id else { return }
                defer { if coordinator.parent.command?.id == command.id { coordinator.parent.command = nil } }
                guard coordinator.contentID == requestedContentID, let window = scroll.window else { return }
                window.makeFirstResponder(view)
                coordinator.execute(command.kind)
            }
        }
    }

    private func editorFont() -> NSFont {
        let base = NSFont.systemFont(ofSize: fontSize)
        switch fontName {
        case "Serif":
            return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: fontSize) } ?? base
        case "Monospaced": return .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        default: return base
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownEditor
        weak var textView: NSTextView?
        var updating = false
        var handledCommand: UUID?
        var contentID: UUID?

        init(_ parent: MarkdownEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard !updating, let textView else { return }
            parent.text = textView.string
        }

        func execute(_ kind: EditorCommand.Kind) {
            guard let textView else { return }
            switch kind {
            case .find:
                let item = NSMenuItem()
                item.tag = NSTextFinder.Action.showReplaceInterface.rawValue
                textView.performFindPanelAction(item)
            case .format(let style):
                guard textView.isEditable,
                      let edit = style.edit(in: textView.string, selection: textView.selectedRange()) else { return }
                textView.breakUndoCoalescing()
                textView.insertText(edit.replacement, replacementRange: edit.range)
                textView.setSelectedRange(edit.selection)
                textView.breakUndoCoalescing()
                textView.undoManager?.setActionName(style.rawValue)
            }
        }
    }
}
