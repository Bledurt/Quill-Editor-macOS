import SwiftUI

@main struct QuillEditorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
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
        .commands { EditorCommands(); LibraryCommands() }

        Window("Library", id: "library") {
            LibraryView(store: delegate.library())
                .preferredColorScheme(colorScheme)
        }
        .defaultSize(width: 1250, height: 760)

        Settings {
            EditorSettings()
                .preferredColorScheme(colorScheme)
        }
    }
}
