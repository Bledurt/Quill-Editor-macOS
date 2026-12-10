import SwiftUI

struct EditorActions {
    var find: () -> Void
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
    }
}
