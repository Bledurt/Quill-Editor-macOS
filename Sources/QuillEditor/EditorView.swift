import SwiftUI
import QuillEditorCore

struct EditorView: View {
    @Binding var text: String
    var contentID: UUID? = nil
    var isEditable = true
    @AppStorage("editorFont") private var fontName = "System"
    @AppStorage("editorFontSize") private var fontSize = 18.0
    @State private var command: EditorCommand?

    var body: some View {
        let wordCount = TextMetrics.wordCount(text)
        let characterCount = text.count

        VStack(spacing: 0) {
            MarkdownEditor(text: $text, fontName: fontName, fontSize: fontSize, contentID: contentID, isEditable: isEditable, command: $command)

            Divider()

            HStack {
                Spacer()
                Text(wordCount == 1 ? "1 word" : "\(wordCount.formatted()) words")
                    .monospacedDigit()
                Text("·").accessibilityHidden(true)
                Text(characterCount == 1 ? "1 character" : "\(characterCount.formatted()) characters")
                    .monospacedDigit()
                    .help("Includes spaces, line breaks, and Markdown syntax")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 600, minHeight: 400)
        .focusedSceneValue(\.editorActions, EditorActions(find: {
            command = EditorCommand(kind: .find)
        }, format: { style in
            command = EditorCommand(kind: .format(style))
        }, canFormat: isEditable))
    }
}
