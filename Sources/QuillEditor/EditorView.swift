import SwiftUI

struct EditorView: View {
    @Binding var text: String

    var body: some View {
        let wordCount = TextMetrics.wordCount(text)
        let characterCount = text.count

        VStack(spacing: 0) {
            TextEditor(text: $text)
                .font(.system(size: 18))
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
