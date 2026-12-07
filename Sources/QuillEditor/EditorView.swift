import SwiftUI

struct EditorView: View {
    @Binding var text: String
    @AppStorage("editorFont") private var fontName = "System"
    @AppStorage("editorFontSize") private var fontSize = 18.0

    private var editorFont: Font {
        switch fontName {
        case "Serif": return .system(size: fontSize, design: .serif)
        case "Monospaced": return .system(size: fontSize, design: .monospaced)
        default: return .system(size: fontSize)
        }
    }

    var body: some View {
        let wordCount = TextMetrics.wordCount(text)
        let characterCount = text.count

        VStack(spacing: 0) {
            TextEditor(text: $text)
                .font(editorFont)
                .padding(24)
                .accessibilityLabel("Markdown source")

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
    }
}
