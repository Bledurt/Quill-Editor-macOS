import SwiftUI

struct EditorActions {
    var find: () -> Void
    var format: (MarkdownFormat) -> Void
    var canFormat = true
}

private struct EditorActionsKey: FocusedValueKey {
    typealias Value = EditorActions
}

extension FocusedValues {
    var editorActions: EditorActions? {
        get { self[EditorActionsKey.self] }
        set { self[EditorActionsKey.self] = newValue }
    }
}

struct EditorCommands: Commands {
    @FocusedValue(\.editorActions) private var actions

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Button("Find and Replace…") { actions?.find() }
                .keyboardShortcut("f")
                .disabled(actions == nil)
        }
        CommandMenu("Format") {
            Button("Bold") { actions?.format(.bold) }
                .keyboardShortcut("b")
                .disabled(actions?.canFormat != true)
            Button("Italic") { actions?.format(.italic) }
                .keyboardShortcut("i")
                .disabled(actions?.canFormat != true)
            Button("Link") { actions?.format(.link) }
                .keyboardShortcut("k")
                .disabled(actions?.canFormat != true)
        }
    }
}
