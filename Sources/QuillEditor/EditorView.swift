import SwiftUI

struct EditorView: View {
    @Binding var text: String

    var body: some View {
        let wordCount = TextMetrics.wordCount(text)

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
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 600, minHeight: 400)
    }
}
