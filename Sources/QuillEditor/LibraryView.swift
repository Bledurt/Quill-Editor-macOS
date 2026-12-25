import SwiftUI
import AppKit
import UniformTypeIdentifiers

private enum LibraryNamePrompt: Hashable, Identifiable {
    case project
    case group(UUID)
    case renameGroup(UUID)
    var id: Self { self }
    var title: String {
        switch self {
        case .project: return "New Project"
        case .group: return "New Group"
        case .renameGroup: return "Rename Group"
        }
    }
    var buttonTitle: String { if case .renameGroup = self { "Save" } else { "Create" } }
    var placeholder: String { self == .project ? "Project name" : "Group name" }
}

struct LibraryView: View {
    @ObservedObject var store: LibraryStore
    @State private var namePrompt: LibraryNamePrompt?
    @State private var enteredName = ""
    @State private var exportError: String?
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let error = store.errorMessage {
                HStack {
                    Text(error).font(.callout).textSelection(.enabled)
                    Spacer()
                    if store.hasUnsavedChanges {
                        Button("Retry Save") { _ = store.save() }
                    } else {
                        Button("Dismiss") { store.errorMessage = nil }
                    }
                }
                .padding(12)
                .background(.orange.opacity(0.12))
                Divider()
            }
            if let error = store.startupError {
                ContentUnavailableView("Couldn't open the library", systemImage: "externaldrive.badge.exclamationmark", description: Text(error))
            } else {
                NavigationSplitView {
                    List(selection: Binding(get: { Optional(store.selection) }, set: { if let value = $0 { store.selectCollection(value) } })) {
                        Section("Library") {
                            Label("Inbox", systemImage: "tray").tag(LibrarySelection.inbox)
                            Label("Trash", systemImage: "trash").tag(LibrarySelection.trash)
                        }
                        Section("Projects") {
                            ForEach(store.projects) { project in
                                Label(project.title, systemImage: "book.closed").tag(LibrarySelection.project(project.id))
                                ForEach(store.groups.filter { $0.projectID == project.id }) { group in
                                    Label(group.title, systemImage: group.isExtra ? "doc.text.magnifyingglass" : "folder")
                                        .padding(.leading, 16).tag(LibrarySelection.group(group.id))
                                }
                            }
                        }
                    }
                    .contextMenu(forSelectionType: LibrarySelection.self) { items in
                        creationMenu(in: items.first ?? store.selection)
                        if let target = items.first, case .group(let id) = target {
                            Divider()
                            Button("Rename Group…") { promptForName(.renameGroup(id)) }
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
                } content: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(store.title).font(.title2.bold()).padding()
                        HStack {
                            TextField("Search this collection", text: $store.search)
                                .textFieldStyle(.roundedBorder)
                            if !store.search.isEmpty {
                                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                                    .buttonStyle(.plain).help("Clear Search").accessibilityLabel("Clear Search")
                            }
                        }.padding(.horizontal).padding(.bottom, 8)
                        if store.visibleSheets.isEmpty {
                            emptySheetList
                        } else {
                            List(selection: Binding(get: { store.selectedSheetID }, set: { store.selectSheet($0) })) {
                                ForEach(store.visibleSheets) { sheet in
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(sheet.title).font(.headline).lineLimit(2)
                                        Text(sheet.preview).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                    .padding(.vertical, 8)
                                    .tag(sheet.id)
                                }
                            }
                            .contextMenu(forSelectionType: UUID.self) { items in
                                sheetContextMenu(for: items)
                            }
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 380)
                } detail: {
                    if let sheet = store.selectedSheet {
                        VStack(spacing: 0) {
                            if sheet.deletedAt != nil {
                                HStack {
                                    Label("In Trash · Read Only", systemImage: "trash")
                                    Spacer()
                                    Button("Restore Sheet") { _ = store.setTrashed(sheet.id, trashed: false) }
                                }.padding()
                                Divider()
                            }
                            EditorView(text: Binding(get: { store.body(for: sheet.id) }, set: { store.updateBody(sheet.id, body: $0) }), contentID: sheet.id, isEditable: sheet.deletedAt == nil)
                        }
                    } else {
                        ContentUnavailableView("Select a Sheet", systemImage: "doc.text", description: Text(store.selection == .trash ? "Sheets in Trash can be restored." : "Create a sheet to start writing."))
                    }
                }
                .navigationSplitViewStyle(.balanced)
            }
        }
        .frame(minWidth: 1040, minHeight: 580)
        .navigationTitle("Library")
        .toolbar {
            Button("New Project…", systemImage: "book.closed") { promptForName(.project) }
                .disabled(store.startupError != nil)
            Button("New Group…", systemImage: "folder.badge.plus") { promptForGroup(in: store.selection) }
                .disabled(store.startupError != nil || store.selectedProjectID == nil)
            Button("New Sheet", systemImage: "square.and.pencil") { _ = store.newSheet() }
                .disabled(!store.canCreateSheet)
            Button("Save Library", systemImage: "square.and.arrow.down") { _ = store.save() }
                .disabled(!store.hasUnsavedChanges)
            Button("Export Sheet as Markdown…", systemImage: "square.and.arrow.up", action: exportSheet)
                .disabled(store.selectedSheet == nil)
            Button("Back Up Library…", systemImage: "externaldrive.badge.plus", action: backupLibrary)
                .disabled(store.startupError != nil)
            if store.startupError == nil {
                Text(store.hasUnsavedChanges ? "Unsaved changes" : "Saved").font(.caption).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $namePrompt) { prompt in
            VStack(alignment: .leading, spacing: 16) {
                Text(prompt.title).font(.title2.bold())
                TextField(prompt.placeholder, text: $enteredName).textFieldStyle(.roundedBorder).focused($nameFocused)
                if let error = store.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
                HStack {
                    Spacer()
                    Button("Cancel") { namePrompt = nil }.keyboardShortcut(.cancelAction)
                    Button(prompt.buttonTitle) {
                        let saved: Bool
                        switch prompt {
                        case .project: saved = store.createProject(title: enteredName)
                        case .group(let projectID): saved = store.createGroup(title: enteredName, in: projectID)
                        case .renameGroup(let id): saved = store.renameGroup(id, title: enteredName)
                        }
                        if saved { namePrompt = nil }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(enteredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 360)
            .onAppear { nameFocused = true }
        }
        .alert("Couldn't Export Sheet", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK") { exportError = nil }
        } message: { Text(exportError ?? "") }
        .focusedSceneValue(\.libraryActions, LibraryActions(newProject: { promptForName(.project) }, newGroup: { promptForGroup(in: store.selection) }, newSheet: { _ = store.newSheet() }, save: { _ = store.save() }, exportSheet: exportSheet, backupLibrary: backupLibrary, importMarkdown: importMarkdown, canCreate: store.startupError == nil, canCreateSheet: store.canCreateSheet, canCreateGroup: store.startupError == nil && store.selectedProjectID != nil, canSave: store.hasUnsavedChanges, canExport: store.selectedSheet != nil))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in _ = store.save() }
        .onDisappear { _ = store.save() }
    }

    private var emptySheetList: some View {
        VStack {
            Spacer()
            if store.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if store.selection == .trash {
                    Text("Trash is Empty").foregroundStyle(.secondary)
                } else {
                    Button("Create a Sheet") { _ = store.newSheet() }
                }
            } else {
                Text("No Matching Sheets").foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .contextMenu { creationMenu(in: store.selection) }
    }

    @ViewBuilder private func creationMenu(in collection: LibrarySelection) -> some View {
        Button("New Page", systemImage: "doc.badge.plus") { _ = store.newSheet(in: collection) }
            .disabled(!store.canCreateSheet(in: collection))
        Button("New Folder…", systemImage: "folder.badge.plus") { promptForGroup(in: collection) }
            .disabled(store.startupError != nil || store.projectID(for: collection) == nil)
        Button("New Project…", systemImage: "book.closed") { promptForName(.project) }
            .disabled(store.startupError != nil)
    }

    @ViewBuilder private func sheetContextMenu(for items: Set<UUID>) -> some View {
        let sheet = items.first.flatMap { id in store.sheets.first { $0.id == id } }
        let collection = sheet.map {
            $0.deletedAt != nil ? LibrarySelection.trash : $0.groupID.map(LibrarySelection.group) ?? .inbox
        } ?? store.selection
        creationMenu(in: collection)
        if let sheet {
            Divider()
            if sheet.deletedAt == nil {
                Menu("Move to") {
                    Button("Inbox") { _ = store.moveSheet(sheet.id, to: nil) }
                        .disabled(sheet.groupID == nil)
                    ForEach(store.projects) { project in
                        Menu(project.title) {
                            ForEach(store.groups.filter { $0.projectID == project.id }) { group in
                                Button(group.title) { _ = store.moveSheet(sheet.id, to: group.id) }
                                    .disabled(sheet.groupID == group.id)
                            }
                        }
                    }
                }
                Divider()
                Button("Move to Trash", role: .destructive) { _ = store.setTrashed(sheet.id, trashed: true) }
            } else {
                Button("Restore Sheet") { _ = store.setTrashed(sheet.id, trashed: false) }
            }
        }
    }

    private func promptForGroup(in collection: LibrarySelection) {
        guard let projectID = store.projectID(for: collection) else { return }
        promptForName(.group(projectID))
    }

    private func promptForName(_ prompt: LibraryNamePrompt) {
        guard store.save() else { return }
        if case .renameGroup(let id) = prompt {
            guard let group = store.groups.first(where: { $0.id == id }) else { return }
            enteredName = group.title
        } else {
            enteredName = ""
        }
        namePrompt = prompt
    }

    private func importMarkdown() {
        guard store.canCreateSheet else { return }
        let panel = NSOpenPanel()
        panel.title = "Import Markdown"
        panel.message = "Add UTF-8 Markdown or text files to \(store.title)."
        panel.allowedContentTypes = [.quillMarkdown, .plainText]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK else { return }
        _ = store.importFiles(panel.urls)
    }

    private func backupLibrary() {
        let panel = NSSavePanel()
        panel.title = "Back Up Library"
        panel.message = "Choose a new file name to keep previous backups."
        panel.allowedContentTypes = [UTType(filenameExtension: "sqlite3") ?? .data]
        panel.canCreateDirectories = true
        let timestamp = Date().formatted(Date.ISO8601FormatStyle(timeZone: .current)).replacingOccurrences(of: ":", with: "-")
        panel.nameFieldStringValue = "Quill Library Backup \(timestamp).sqlite3"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        _ = store.backupLibrary(to: url)
    }

    private func exportSheet() {
        guard let sheet = store.selectedSheet else { return }
        let panel = NSSavePanel()
        panel.title = "Export Sheet as Markdown"
        panel.allowedContentTypes = [.quillMarkdown]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = String(sheet.title.prefix(60))
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") + ".md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.exportSelectedSheet(to: url) }
        catch { exportError = error.localizedDescription }
    }
}
