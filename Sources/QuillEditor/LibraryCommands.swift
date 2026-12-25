import SwiftUI

struct LibraryActions {
    var newProject: () -> Void
    var newGroup: () -> Void
    var newSheet: () -> Void
    var save: () -> Void
    var exportSheet: () -> Void
    var backupLibrary: () -> Void
    var importMarkdown: () -> Void
    var canCreate: Bool
    var canCreateSheet: Bool
    var canCreateGroup: Bool
    var canSave: Bool
    var canExport: Bool
}

private struct LibraryActionsKey: FocusedValueKey {
    typealias Value = LibraryActions
}

extension FocusedValues {
    var libraryActions: LibraryActions? {
        get { self[LibraryActionsKey.self] }
        set { self[LibraryActionsKey.self] = newValue }
    }
}

struct LibraryCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.libraryActions) private var actions

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Open Library") { openWindow(id: "library") }
                .keyboardShortcut("l", modifiers: [.command, .shift])
            if let actions {
                Button("New Library Sheet", action: actions.newSheet)
                    .keyboardShortcut("n", modifiers: [.command, .option]).disabled(!actions.canCreateSheet)
                Button("New Project…", action: actions.newProject)
                    .keyboardShortcut("n", modifiers: [.command, .shift]).disabled(!actions.canCreate)
                Button("New Group…", action: actions.newGroup).disabled(!actions.canCreateGroup)
                Divider()
                Button("Import Markdown…", action: actions.importMarkdown)
                    .keyboardShortcut("i", modifiers: [.command, .shift]).disabled(!actions.canCreateSheet)
                Button("Export Sheet as Markdown…", action: actions.exportSheet)
                    .keyboardShortcut("e", modifiers: [.command, .shift]).disabled(!actions.canExport)
                Button("Back Up Library…", action: actions.backupLibrary).disabled(!actions.canCreate)
            }
        }
        if let actions {
            CommandGroup(replacing: .saveItem) {
                Button("Close Window") { NSApplication.shared.keyWindow?.performClose(nil) }
                    .keyboardShortcut("w")
                Button("Save Library", action: actions.save)
                    .keyboardShortcut("s").disabled(!actions.canSave)
            }
        }
    }
}
