import Foundation
import Combine
import QuillEditorCore

enum LibrarySelection: Hashable {
    case inbox, trash, project(UUID), group(UUID)
}

@MainActor final class LibraryStore: ObservableObject {
    @Published private(set) var projects: [Project] = []
    @Published private(set) var groups: [WritingGroup] = []
    @Published private(set) var sheets: [Sheet] = []
    @Published private(set) var selection: LibrarySelection = .inbox
    @Published private(set) var selectedSheetID: UUID?
    @Published private(set) var startupError: String?
    @Published private(set) var hasUnsavedChanges = false
    @Published var errorMessage: String?
    @Published var search = ""
    let libraryURL: URL
    private var repository: LibraryRepository?
    private var pending: [UUID: String] = [:]
    private var autosaveTask: Task<Void, Never>?

    static var defaultURL: URL {
        let directory: URL
        if let path = ProcessInfo.processInfo.environment["QUILL_LIBRARY_DIR"] {
            directory = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Quill-Editor-Starter", isDirectory: true)
        }
        return directory.appendingPathComponent("Library.sqlite3")
    }

    init(url: URL) {
        libraryURL = url
        do {
            repository = try LibraryRepository(url: url)
            try reload()
            if visibleSheets.isEmpty, let first = projects.first { selection = .project(first.id) }
            selectedSheetID = visibleSheets.first?.id
        } catch { startupError = error.localizedDescription }
    }

    var title: String {
        switch selection {
        case .inbox: return "Inbox"
        case .trash: return "Trash"
        case .project(let id): return projects.first { $0.id == id }?.title ?? "Project"
        case .group(let id): return groups.first { $0.id == id }?.title ?? "Group"
        }
    }

    var visibleSheets: [Sheet] {
        let candidates: [Sheet]
        switch selection {
        case .trash: candidates = sheets.filter { $0.deletedAt != nil }
        case .inbox: candidates = sheets.filter { $0.groupID == nil && $0.deletedAt == nil }
        case .project(let id):
            let ids = Set(groups.filter { $0.projectID == id }.map(\.id))
            candidates = sheets.filter { $0.deletedAt == nil && $0.groupID.map(ids.contains) == true }
        case .group(let id): candidates = sheets.filter { $0.deletedAt == nil && $0.groupID == id }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? candidates : candidates.filter { $0.body.localizedStandardContains(query) }
    }

    var selectedSheet: Sheet? { sheets.first { $0.id == selectedSheetID } }
    var selectedProjectID: UUID? { projectID(for: selection) }
    func projectID(for collection: LibrarySelection) -> UUID? {
        switch collection {
        case .inbox, .trash: return nil
        case .project(let id): return projects.contains { $0.id == id } ? id : nil
        case .group(let id): return groups.first { $0.id == id }?.projectID
        }
    }
    func body(for id: UUID) -> String { sheets.first { $0.id == id }?.body ?? "" }
    var canCreateSheet: Bool { canCreateSheet(in: selection) }
    func canCreateSheet(in collection: LibrarySelection) -> Bool {
        guard startupError == nil else { return false }
        switch collection {
        case .inbox: return true
        case .trash: return false
        case .project(let id): return projects.contains { $0.id == id }
        case .group(let id): return groups.contains { $0.id == id }
        }
    }

    func selectCollection(_ selection: LibrarySelection) {
        guard selection != self.selection, save() else { return }
        self.selection = selection
        search = ""
        selectedSheetID = visibleSheets.first?.id
    }

    func selectSheet(_ id: UUID?) {
        guard id != selectedSheetID, id == nil || visibleSheets.contains(where: { $0.id == id }), save() else { return }
        selectedSheetID = id
    }

    func updateBody(_ id: UUID, body: String) {
        guard let index = sheets.firstIndex(where: { $0.id == id }),
              sheets[index].deletedAt == nil, !sheets[index].body.utf8.elementsEqual(body.utf8) else { return }
        sheets[index].body = body
        sheets[index].updatedAt = Date()
        pending[id] = body
        hasUnsavedChanges = true
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(500)) }
            catch { return }
            _ = self?.save()
        }
    }

    @discardableResult func save() -> Bool {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard !pending.isEmpty else { return true }
        do {
            guard let repository else { throw LibraryError.database("The library is unavailable.") }
            try repository.saveBodies(pending)
            pending.removeAll()
            hasUnsavedChanges = false
            errorMessage = nil
            return true
        } catch {
            errorMessage = "Your edits are still in memory. " + error.localizedDescription
            return false
        }
    }

    @discardableResult func createProject(title: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard startupError == nil, !title.isEmpty, save(), let repository else { return false }
        do {
            let id = try repository.createProject(title: title)
            try reload()
            selection = .project(id)
            search = ""
            selectedSheetID = visibleSheets.first?.id
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult func createGroup(title: String, in projectID: UUID? = nil) -> Bool {
        guard startupError == nil, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let projectID = projectID ?? selectedProjectID, projects.contains(where: { $0.id == projectID }),
              save(), let repository else { return false }
        do {
            let id = try repository.createGroup(projectID: projectID, title: title)
            try reload()
            selection = .group(id)
            search = ""
            selectedSheetID = nil
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult func renameGroup(_ id: UUID, title: String) -> Bool {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              groups.contains(where: { $0.id == id }), save(), let repository else { return false }
        do {
            try repository.renameGroup(id, title: title)
            try reload()
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult func newSheet(in collection: LibrarySelection? = nil) -> Bool {
        let destination = collection ?? selection
        guard canCreateSheet(in: destination), save(), let repository else { return false }
        do {
            let id = try repository.createSheet(groupID: destinationGroupID(for: destination))
            try reload()
            selection = destination
            search = ""
            selectedSheetID = id
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult func importFiles(_ urls: [URL]) -> Bool {
        guard canCreateSheet, !urls.isEmpty, save(), let repository else { return false }
        do {
            let bodies = try urls.map { url in
                guard let text = String(data: try Data(contentsOf: url), encoding: .utf8) else {
                    throw LibraryError.database("Could not import \(url.lastPathComponent). Choose UTF-8 Markdown or text files.")
                }
                return text
            }
            let ids = try repository.createSheets(groupID: destinationGroupID(), bodies: bodies)
            try reload()
            search = ""
            selectedSheetID = ids.last
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    private func destinationGroupID(for collection: LibrarySelection? = nil) throws -> UUID? {
        switch collection ?? selection {
        case .trash: throw LibraryError.database("Choose Inbox or a project group before importing or creating sheets.")
        case .inbox: return nil
        case .group(let id): return id
        case .project(let id):
            guard let group = groups.first(where: { $0.projectID == id && !$0.isExtra && $0.parentID == nil }) else {
                throw LibraryError.database("This project has no manuscript group.")
            }
            return group.id
        }
    }

    @discardableResult func moveSheet(_ id: UUID, to groupID: UUID?) -> Bool {
        guard sheets.contains(where: { $0.id == id && $0.deletedAt == nil }), save(), let repository else { return false }
        do {
            try repository.moveSheet(id, to: groupID)
            try reload()
            selectFirstIfNeeded()
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult func setTrashed(_ id: UUID, trashed: Bool) -> Bool {
        guard sheets.contains(where: { $0.id == id }), save(), let repository else { return false }
        do {
            try repository.setTrashed(id, trashed: trashed)
            try reload()
            selectFirstIfNeeded()
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult func backupLibrary(to url: URL) -> Bool {
        guard save(), let repository else { return false }
        do {
            try repository.backup(to: url)
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    func exportSelectedSheet(to url: URL) throws {
        guard let sheet = selectedSheet else { throw LibraryError.database("Select a sheet to export.") }
        try Data(sheet.body.utf8).write(to: url, options: .atomic)
    }

    private func selectFirstIfNeeded() {
        if !visibleSheets.contains(where: { $0.id == selectedSheetID }) {
            selectedSheetID = visibleSheets.first?.id
        }
    }

    private func reload() throws {
        guard let repository else { return }
        let projects = try repository.projects()
        let groups = try repository.groups()
        let sheets = try repository.sheets()
        self.projects = projects
        self.groups = groups
        self.sheets = sheets
    }
}
