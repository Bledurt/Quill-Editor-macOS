import SwiftUI

struct EditorView: View {
    @Binding var text: String

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 18))
            .padding(24)
            .frame(minWidth: 600, minHeight: 400)
            .accessibilityLabel("Markdown source")
    }
}
