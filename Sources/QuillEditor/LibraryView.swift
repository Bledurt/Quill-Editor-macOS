import SwiftUI
import AppKit

struct LibraryView: View {
    @ObservedObject var store: LibraryStore
    @State private var showNewProject = false
    @State private var projectName = ""
    @FocusState private var projectNameFocused: Bool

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
                            Spacer()
                            if store.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button("Create a Sheet") { _ = store.newSheet() }
                                    .frame(maxWidth: .infinity)
                            } else {
                                Text("No Matching Sheets").foregroundStyle(.secondary).frame(maxWidth: .infinity)
                            }
                            Spacer()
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
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 380)
                } detail: {
                    if let sheet = store.selectedSheet {
                        EditorView(text: Binding(get: { store.body(for: sheet.id) }, set: { store.updateBody(sheet.id, body: $0) }), contentID: sheet.id)
                    } else {
                        ContentUnavailableView("Select a Sheet", systemImage: "doc.text", description: Text("Create a sheet to start writing."))
                    }
                }
                .navigationSplitViewStyle(.balanced)
            }
        }
        .frame(minWidth: 1040, minHeight: 580)
        .navigationTitle("Library")
        .toolbar {
            Button("New Project…", systemImage: "folder.badge.plus", action: promptForProject)
                .disabled(store.startupError != nil)
            Button("New Sheet", systemImage: "square.and.pencil") { _ = store.newSheet() }
                .disabled(store.startupError != nil)
            Button("Save Library", systemImage: "square.and.arrow.down") { _ = store.save() }
                .disabled(!store.hasUnsavedChanges)
            if store.startupError == nil {
                Text(store.hasUnsavedChanges ? "Unsaved changes" : "Saved").font(.caption).foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $showNewProject) {
            VStack(alignment: .leading, spacing: 16) {
                Text("New Project").font(.title2.bold())
                TextField("Project name", text: $projectName).textFieldStyle(.roundedBorder).focused($projectNameFocused)
                if let error = store.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
                HStack {
                    Spacer()
                    Button("Cancel") { showNewProject = false }.keyboardShortcut(.cancelAction)
                    Button("Create") {
                        if store.createProject(title: projectName) { showNewProject = false }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 360)
            .onAppear { projectNameFocused = true }
        }
        .focusedSceneValue(\.libraryActions, LibraryActions(newProject: promptForProject, newSheet: { _ = store.newSheet() }, save: { _ = store.save() }, canCreate: store.startupError == nil, canSave: store.hasUnsavedChanges))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in _ = store.save() }
        .onDisappear { _ = store.save() }
    }

    private func promptForProject() {
        guard store.save() else { return }
        projectName = ""
        showNewProject = true
    }
}
