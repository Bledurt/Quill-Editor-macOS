import SwiftUI

@main struct QuillEditorApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            EditorView(text: file.$document.text)
        }
        .defaultSize(width: 900, height: 650)

        Settings { EditorSettings() }
    }
}
