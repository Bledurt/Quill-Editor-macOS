import SwiftUI

@main struct QuillEditorApp: App {
    @AppStorage("appearance") private var appearance = "system"

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            EditorView(text: file.$document.text)
                .preferredColorScheme(colorScheme)
        }
        .defaultSize(width: 900, height: 650)
        .commands { EditorCommands() }

        Settings {
            EditorSettings()
                .preferredColorScheme(colorScheme)
        }
    }
}
