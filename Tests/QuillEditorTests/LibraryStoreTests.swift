import Foundation
import CSQLite
import XCTest
import QuillEditorCore
@testable import QuillEditor

final class LibraryStoreTests: XCTestCase {
    @MainActor func testContextPageCreationUsesTheClickedCollection() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "First book"))
            let research = try XCTUnwrap(store.groups.first { $0.isExtra })
            XCTAssertTrue(store.createProject(title: "Second book"))
            XCTAssertTrue(store.newSheet())
            let previous = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(previous, body: "Keep the current draft")
            store.search = "Keep"
            XCTAssertTrue(store.newSheet(in: .group(research.id)))
            XCTAssertEqual(store.selection, .group(research.id))
            XCTAssertEqual(store.selectedSheet?.groupID, research.id)
            XCTAssertEqual(store.search, "")
            XCTAssertEqual(LibraryStore(url: url).body(for: previous), "Keep the current draft")
            store.selectCollection(.trash)
            XCTAssertTrue(store.newSheet(in: .inbox))
            XCTAssertEqual(store.selection, .inbox)
            XCTAssertNil(store.selectedSheet?.groupID)
            XCTAssertFalse(store.newSheet(in: .trash))
            XCTAssertFalse(store.newSheet(in: .group(UUID())))
            XCTAssertFalse(store.newSheet(in: .project(UUID())))
            XCTAssertEqual(store.sheets.count, 3)
        }
    }

    @MainActor func testContextFolderCreationUsesTheCapturedProject() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "First book"))
            let firstProject = try XCTUnwrap(store.selectedProjectID)
            XCTAssertTrue(store.createProject(title: "Second book"))
            XCTAssertTrue(store.newSheet())
            let previous = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(previous, body: "Pending writing")
            XCTAssertTrue(store.createGroup(title: "Context folder", in: firstProject))
            let folder = try XCTUnwrap(store.groups.last)
            XCTAssertEqual(folder.projectID, firstProject)
            XCTAssertEqual(store.selection, .group(folder.id))
            XCTAssertEqual(folder.title, "Context folder")
            XCTAssertEqual(LibraryStore(url: url).body(for: previous), "Pending writing")
            XCTAssertFalse(store.createGroup(title: "Missing project", in: UUID()))
            XCTAssertEqual(store.groups.last, folder)
        }
    }

    @MainActor func testContextCreationKeepsTheOriginalSelectionWhenSavingOrCreationFails() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Target book"))
            let target = store.selection
            let targetProject = try XCTUnwrap(store.selectedProjectID)
            XCTAssertTrue(store.createProject(title: "Current book"))
            let originalSelection = store.selection
            XCTAssertTrue(store.newSheet())
            let previous = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(previous, body: "Unsaved writing")
            store.search = "Unsaved"
            try executeSQL("CREATE TRIGGER reject_saves BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected save failure'); END", at: url)
            XCTAssertFalse(store.newSheet(in: target))
            XCTAssertFalse(store.createGroup(title: "Folder", in: targetProject))
            XCTAssertEqual(store.selection, originalSelection)
            XCTAssertEqual(store.selectedSheetID, previous)
            XCTAssertEqual(store.search, "Unsaved")
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(store.body(for: previous), "Unsaved writing")
            try executeSQL("DROP TRIGGER reject_saves; CREATE TRIGGER reject_creation BEFORE INSERT ON sheets BEGIN SELECT RAISE(FAIL, 'Injected create failure'); END", at: url)
            XCTAssertFalse(store.newSheet(in: target))
            XCTAssertEqual(store.selection, originalSelection)
            XCTAssertEqual(store.selectedSheetID, previous)
            XCTAssertEqual(store.search, "Unsaved")
            XCTAssertEqual(LibraryStore(url: url).body(for: previous), "Unsaved writing")
            XCTAssertEqual(store.sheets.count, 1)
        }
    }

    @MainActor func testImportPreservesSourceFilesAndUsesTheSelectedDestination() throws {
        try withTemporaryLibrary { url in
            let directory = url.deletingLastPathComponent()
            let markdown = directory.appendingPathComponent("Writing.md")
            let empty = directory.appendingPathComponent("Empty.txt")
            let body = "# Żółć 👩🏽‍💻\n\ncafe\u{301}\0After a null"
            try Data(body.utf8).write(to: markdown)
            try Data().write(to: empty)
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let research = try XCTUnwrap(store.groups.first { $0.isExtra })
            store.selectCollection(.group(research.id))
            store.search = "No matches"
            XCTAssertTrue(store.importFiles([markdown, empty]))
            XCTAssertEqual(store.search, "")
            XCTAssertEqual(store.visibleSheets.count, 2)
            XCTAssertTrue(store.visibleSheets.allSatisfy { $0.groupID == research.id })
            XCTAssertEqual(Array(try XCTUnwrap(store.visibleSheets.first).body.utf8), Array(body.utf8))
            XCTAssertEqual(store.selectedSheetID, store.visibleSheets.last?.id)
            XCTAssertEqual(store.selectedSheet?.body, "")
            XCTAssertEqual(try Data(contentsOf: markdown), Data(body.utf8))
            XCTAssertEqual(try Data(contentsOf: empty), Data())
            store.selectCollection(.trash)
            XCTAssertFalse(store.importFiles([markdown]))
            XCTAssertTrue(store.createProject(title: "Second book"))
            let projectID = try XCTUnwrap(store.selectedProjectID)
            XCTAssertTrue(store.importFiles([markdown]))
            XCTAssertEqual(store.selectedSheet?.groupID, store.groups.first { $0.projectID == projectID && !$0.isExtra }?.id)
            store.selectCollection(.inbox)
            XCTAssertTrue(store.importFiles([empty]))
            XCTAssertNil(store.selectedSheet?.groupID)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().count, 4)
        }
    }

    @MainActor func testInvalidImportLeavesNoPartialSheetsOrSelectionChanges() throws {
        try withTemporaryLibrary { url in
            let directory = url.deletingLastPathComponent()
            let valid = directory.appendingPathComponent("Valid.md")
            let invalid = directory.appendingPathComponent("Invalid.txt")
            try Data("Valid text".utf8).write(to: valid)
            try Data([0xFF, 0xFE, 0x80]).write(to: invalid)
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Keep current writing")
            store.search = "Keep"
            XCTAssertFalse(store.importFiles([valid, invalid]))
            XCTAssertEqual(store.sheets.map(\.id), [id])
            XCTAssertEqual(store.selectedSheetID, id)
            XCTAssertEqual(store.search, "Keep")
            XCTAssertTrue(store.errorMessage?.contains("Invalid.txt") == true)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().map(\.body), ["Keep current writing"])
            XCTAssertEqual(try Data(contentsOf: invalid), Data([0xFF, 0xFE, 0x80]))
        }
    }

    @MainActor func testFailedSaveBlocksImportAndPreservesTheEditorBuffer() throws {
        try withTemporaryLibrary { url in
            let file = url.deletingLastPathComponent().appendingPathComponent("Incoming.md")
            try Data("Incoming".utf8).write(to: file)
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Original")
            XCTAssertTrue(store.save())
            store.updateBody(id, body: "Pending edit")
            try executeSQL("CREATE TRIGGER reject_saves BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected save failure'); END", at: url)
            XCTAssertFalse(store.importFiles([file]))
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(store.selectedSheetID, id)
            XCTAssertEqual(store.body(for: id), "Pending edit")
            XCTAssertEqual(try LibraryRepository(url: url).sheets().map(\.body), ["Original"])
            XCTAssertNotNil(store.errorMessage)
        }
    }

    @MainActor func testBackupFlushesPendingEditsAndKeepsSelection() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Latest unsaved text")
            let backup = url.deletingLastPathComponent().appendingPathComponent("Backup.sqlite3")
            XCTAssertTrue(store.backupLibrary(to: backup))
            XCTAssertFalse(store.hasUnsavedChanges)
            XCTAssertEqual(store.selectedSheetID, id)
            XCTAssertEqual(try LibraryRepository(url: backup).sheets().first?.body, "Latest unsaved text")
        }
    }

    @MainActor func testFailedSavePreventsCreatingAStaleBackup() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Must be included")
            try executeSQL("CREATE TRIGGER reject_saves BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected save failure'); END", at: url)
            let backup = url.deletingLastPathComponent().appendingPathComponent("Backup.sqlite3")
            XCTAssertFalse(store.backupLibrary(to: backup))
            XCTAssertFalse(FileManager.default.fileExists(atPath: backup.path))
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(store.body(for: id), "Must be included")
            XCTAssertNotNil(store.errorMessage)
        }
    }

    @MainActor func testRenamingAGroupKeepsTheCurrentSheetAndSearch() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let group = try XCTUnwrap(store.groups.first)
            store.selectCollection(.group(group.id))
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Pending text")
            store.search = "pending"
            XCTAssertTrue(store.renameGroup(group.id, title: "  Chapter One  "))
            XCTAssertEqual(store.title, "Chapter One")
            XCTAssertEqual(store.selection, .group(group.id))
            XCTAssertEqual(store.selectedSheetID, id)
            XCTAssertEqual(store.search, "pending")
            XCTAssertFalse(store.hasUnsavedChanges)
            XCTAssertEqual(LibraryStore(url: url).body(for: id), "Pending text")
            XCTAssertFalse(store.renameGroup(group.id, title: "  \n "))
            XCTAssertEqual(store.title, "Chapter One")
        }
    }

    @MainActor func testFailedGroupRenamesPreserveNamesAndPendingEdits() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let group = try XCTUnwrap(store.groups.first)
            store.selectCollection(.group(group.id))
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Keep these edits")
            try executeSQL("CREATE TRIGGER reject_saves BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected save failure'); END", at: url)
            XCTAssertFalse(store.renameGroup(group.id, title: "New name"))
            XCTAssertEqual(store.title, group.title)
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(store.body(for: id), "Keep these edits")
            try executeSQL("DROP TRIGGER reject_saves; CREATE TRIGGER reject_renames BEFORE UPDATE OF title ON groups BEGIN SELECT RAISE(FAIL, 'Injected rename failure'); END", at: url)
            XCTAssertFalse(store.renameGroup(group.id, title: "New name"))
            XCTAssertEqual(store.title, group.title)
            XCTAssertEqual(store.selectedSheetID, id)
            XCTAssertNotNil(store.errorMessage)
            try executeSQL("DROP TRIGGER reject_renames", at: url)
            XCTAssertTrue(store.renameGroup(group.id, title: "New name"))
            XCTAssertEqual(store.title, "New name")
            XCTAssertEqual(LibraryStore(url: url).body(for: id), "Keep these edits")
        }
    }

    @MainActor func testExportUsesTheLatestBufferWithoutClearingSaveFailures() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            let output = url.deletingLastPathComponent().appendingPathComponent("Export.md")
            XCTAssertThrowsError(try store.exportSelectedSheet(to: output))
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            let body = "# Export\n\ncafe\u{301}\0Żółć 👩🏽‍💻"
            store.updateBody(id, body: body)
            try executeSQL("CREATE TRIGGER reject_updates BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected write failure'); END", at: url)
            XCTAssertFalse(store.save())
            let saveError = store.errorMessage
            try store.exportSelectedSheet(to: output)
            XCTAssertEqual(try Data(contentsOf: output), Data(body.utf8))
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(store.errorMessage, saveError)
            XCTAssertThrowsError(try store.exportSelectedSheet(to: output.appendingPathComponent("Invalid.md")))
            XCTAssertEqual(try Data(contentsOf: output), Data(body.utf8))
        }
    }

    @MainActor func testTrashIsReadOnlyAndRestoresToTheOriginalGroup() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let project = store.selection
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            let groupID = store.selectedSheet?.groupID
            store.updateBody(id, body: "Pending text to keep")
            XCTAssertTrue(store.setTrashed(id, trashed: true))
            XCTAssertTrue(store.visibleSheets.isEmpty)
            store.selectCollection(.trash)
            XCTAssertEqual(store.visibleSheets.map(\.id), [id])
            XCTAssertFalse(store.canCreateSheet)
            XCTAssertFalse(store.newSheet())
            XCTAssertFalse(store.moveSheet(id, to: nil))
            store.updateBody(id, body: "Must not replace Trash")
            XCTAssertEqual(store.body(for: id), "Pending text to keep")
            XCTAssertEqual(LibraryStore(url: url).sheets.first?.deletedAt, store.selectedSheet?.deletedAt)
            XCTAssertTrue(store.setTrashed(id, trashed: false))
            XCTAssertTrue(store.visibleSheets.isEmpty)
            store.selectCollection(project)
            XCTAssertEqual(store.selectedSheet?.groupID, groupID)
            XCTAssertEqual(store.selectedSheet?.body, "Pending text to keep")
        }
    }

    @MainActor func testFailedTrashOperationKeepsTheSheetVisible() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(id, body: "Keep me")
            try executeSQL("CREATE TRIGGER reject_trash BEFORE UPDATE OF deleted_at ON sheets BEGIN SELECT RAISE(FAIL, 'Injected trash failure'); END", at: url)
            XCTAssertFalse(store.setTrashed(id, trashed: true))
            XCTAssertEqual(store.visibleSheets.map(\.id), [id])
            XCTAssertNil(store.selectedSheet?.deletedAt)
            XCTAssertEqual(store.body(for: id), "Keep me")
            XCTAssertNotNil(store.errorMessage)
        }
    }

    @MainActor func testMovingSheetsSavesEditsAndKeepsFailedMovesInTheSource() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let draft = try XCTUnwrap(store.groups.first { !$0.isExtra })
            let research = try XCTUnwrap(store.groups.first { $0.isExtra })
            store.selectCollection(.group(draft.id))
            XCTAssertTrue(store.newSheet())
            let first = try XCTUnwrap(store.selectedSheetID)
            XCTAssertTrue(store.newSheet())
            let second = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(second, body: "Pending text")
            try executeSQL("CREATE TRIGGER reject_moves BEFORE UPDATE OF group_id ON sheets BEGIN SELECT RAISE(FAIL, 'Injected move failure'); END", at: url)
            XCTAssertFalse(store.moveSheet(second, to: research.id))
            XCTAssertEqual(store.selectedSheetID, second)
            XCTAssertEqual(store.selectedSheet?.groupID, draft.id)
            XCTAssertNotNil(store.errorMessage)
            try executeSQL("DROP TRIGGER reject_moves", at: url)
            XCTAssertTrue(store.moveSheet(second, to: research.id))
            XCTAssertEqual(store.visibleSheets.map(\.id), [first])
            XCTAssertEqual(store.selectedSheetID, first)
            store.selectCollection(.group(research.id))
            XCTAssertEqual(store.visibleSheets.map(\.id), [second])
            XCTAssertEqual(store.selectedSheet?.body, "Pending text")
            XCTAssertEqual(LibraryStore(url: url).body(for: second), "Pending text")
        }
    }

    @MainActor func testNewGroupsStayInTheSelectedProjectAndSurviveReopening() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertFalse(store.createGroup(title: "Orphan"))
            XCTAssertTrue(store.createProject(title: "Book"))
            let projectID = try XCTUnwrap(store.selectedProjectID)
            XCTAssertTrue(store.createGroup(title: "  Chapter Two  "))
            let group = try XCTUnwrap(store.groups.last)
            XCTAssertEqual(group.title, "Chapter Two")
            XCTAssertEqual(group.projectID, projectID)
            XCTAssertEqual(store.selection, .group(group.id))
            XCTAssertFalse(store.createGroup(title: "  \n "))
            XCTAssertTrue(store.newSheet())
            XCTAssertEqual(store.selectedSheet?.groupID, group.id)
            XCTAssertEqual(LibraryStore(url: url).groups.last, group)
        }
    }

    @MainActor func testGroupNavigationSeparatesDraftAndResearchSheets() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let project = store.selection
            let draft = try XCTUnwrap(store.groups.first { !$0.isExtra })
            let research = try XCTUnwrap(store.groups.first { $0.isExtra })
            store.selectCollection(.group(draft.id))
            XCTAssertTrue(store.newSheet())
            let manuscript = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(manuscript, body: "Draft text")
            store.selectCollection(.group(research.id))
            XCTAssertEqual(store.title, "Research")
            XCTAssertTrue(store.visibleSheets.isEmpty)
            XCTAssertTrue(store.newSheet())
            let notes = try XCTUnwrap(store.selectedSheet)
            XCTAssertEqual(notes.groupID, research.id)
            store.updateBody(notes.id, body: "Source notes")
            store.selectCollection(project)
            XCTAssertEqual(store.visibleSheets.map(\.id), [manuscript, notes.id])
            store.selectCollection(.group(draft.id))
            XCTAssertEqual(store.visibleSheets.map(\.id), [manuscript])
            XCTAssertEqual(store.body(for: manuscript), "Draft text")
            XCTAssertEqual(try LibraryRepository(url: url).sheets().last?.body, "Source notes")
        }
    }

    @MainActor func testSearchUsesCurrentCollectionAndKeepsTheEditorBuffer() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let project = store.selection
            XCTAssertTrue(store.newSheet())
            let first = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(first, body: "# Chapter\n\nA café in Warsaw.")
            XCTAssertTrue(store.newSheet())
            let second = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(second, body: "Another chapter")
            store.search = "  CAFE  "
            XCTAssertEqual(store.visibleSheets.map(\.id), [first])
            XCTAssertEqual(store.selectedSheetID, second)
            XCTAssertEqual(store.body(for: second), "Another chapter")
            store.search = "missing"
            XCTAssertTrue(store.visibleSheets.isEmpty)
            XCTAssertEqual(store.selectedSheetID, second)
            store.selectCollection(.inbox)
            XCTAssertEqual(store.search, "")
            XCTAssertTrue(store.visibleSheets.isEmpty)
            XCTAssertTrue(store.newSheet())
            store.updateBody(try XCTUnwrap(store.selectedSheetID), body: "Café in Inbox")
            store.search = "cafe"
            XCTAssertEqual(store.visibleSheets.count, 1)
            store.selectCollection(project)
            store.search = "cafe"
            XCTAssertEqual(store.visibleSheets.map(\.id), [first])
            XCTAssertTrue(store.newSheet())
            XCTAssertEqual(store.search, "")
            XCTAssertEqual(store.visibleSheets.count, 3)
        }
    }

    @MainActor func testAutosavePersistsTheLatestBufferWithoutLeavingTheSheet() async throws {
        try await withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            for index in 0..<100 { store.updateBody(id, body: "Draft \(index)") }
            let body = "# Żółć 👩🏽‍💻\n\ncafe\u{301}\0Latest edit."
            store.updateBody(id, body: body)
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.body, "")

            try await waitUntil { !store.hasUnsavedChanges }
            XCTAssertEqual(store.selectedSheetID, id)
            XCTAssertNil(store.errorMessage)
            let reopened = LibraryStore(url: url)
            XCTAssertEqual(Array(reopened.body(for: id).utf8), Array(body.utf8))
        }
    }

    @MainActor func testFailedAutosaveKeepsEditsAndCanRecover() async throws {
        try await withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            try executeSQL("CREATE TRIGGER reject_updates BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected write failure'); END", at: url)
            store.updateBody(id, body: "Unsaved 👩🏽‍💻")

            try await waitUntil { store.errorMessage != nil }
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertEqual(store.body(for: id), "Unsaved 👩🏽‍💻")
            XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.body, "")

            try executeSQL("DROP TRIGGER reject_updates", at: url)
            XCTAssertTrue(store.save())
            XCTAssertFalse(store.hasUnsavedChanges)
            XCTAssertNil(store.errorMessage)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.body, "Unsaved 👩🏽‍💻")

            store.updateBody(id, body: "Autosave after recovery")
            try await waitUntil { !store.hasUnsavedChanges }
            XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.body, "Autosave after recovery")
        }
    }

    @MainActor func testProjectSheetsAndEditsSurviveReopening() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "  My book  "))
            XCTAssertEqual(store.projects.first?.title, "My book")
            XCTAssertTrue(store.newSheet())
            let id = try XCTUnwrap(store.selectedSheetID)
            let body = "# Żółć 👩🏽‍💻\n\ncafe\u{301}\0More text."
            store.updateBody(id, body: body)
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertTrue(store.save())
            XCTAssertFalse(store.hasUnsavedChanges)

            let reopened = LibraryStore(url: url)
            XCTAssertEqual(reopened.projects, store.projects)
            XCTAssertEqual(reopened.selectedSheetID, id)
            XCTAssertEqual(Array(reopened.body(for: id).utf8), Array(body.utf8))
        }
    }

    @MainActor func testSwitchingSheetsSavesThePendingBuffer() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.newSheet())
            let first = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(first, body: "First")
            XCTAssertTrue(store.newSheet())
            let second = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(second, body: "Second")
            store.selectSheet(first)
            XCTAssertFalse(store.hasUnsavedChanges)
            XCTAssertEqual(store.selectedSheetID, first)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().map(\.body), ["First", "Second"])
        }
    }

    @MainActor func testInboxAndProjectCollectionsStaySeparate() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let project = try XCTUnwrap(store.projects.first)
            XCTAssertTrue(store.newSheet())
            let manuscript = try XCTUnwrap(store.selectedSheet)
            XCTAssertNotNil(manuscript.groupID)
            store.updateBody(manuscript.id, body: "Manuscript")
            store.selectCollection(.inbox)
            XCTAssertTrue(store.visibleSheets.isEmpty)
            XCTAssertTrue(store.newSheet())
            let inbox = try XCTUnwrap(store.selectedSheet)
            XCTAssertNil(inbox.groupID)
            store.selectCollection(.project(project.id))
            XCTAssertEqual(store.visibleSheets.map(\.id), [manuscript.id])
        }
    }

    @MainActor func testSaveFailuresKeepTextAndBlockNavigationUntilRetrySucceeds() throws {
        try withTemporaryLibrary { url in
            let store = LibraryStore(url: url)
            XCTAssertTrue(store.createProject(title: "Book"))
            let selection = store.selection
            XCTAssertTrue(store.newSheet())
            let first = try XCTUnwrap(store.selectedSheetID)
            store.updateBody(first, body: "Original")
            XCTAssertTrue(store.newSheet())
            let second = try XCTUnwrap(store.selectedSheetID)
            store.selectSheet(first)
            try executeSQL("CREATE TRIGGER reject_updates BEFORE UPDATE ON sheets BEGIN SELECT RAISE(FAIL, 'Injected write failure'); END", at: url)

            store.updateBody(first, body: "Unsaved 👩🏽‍💻")
            store.selectSheet(second)
            XCTAssertEqual(store.selectedSheetID, first)
            store.selectCollection(.inbox)
            XCTAssertEqual(store.selection, selection)
            XCTAssertEqual(store.body(for: first), "Unsaved 👩🏽‍💻")
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.body, "Original")

            try executeSQL("DROP TRIGGER reject_updates", at: url)
            XCTAssertTrue(store.save())
            XCTAssertFalse(store.hasUnsavedChanges)
            XCTAssertNil(store.errorMessage)
            store.selectSheet(second)
            XCTAssertEqual(store.selectedSheetID, second)
            XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.body, "Unsaved 👩🏽‍💻")
        }
    }

    @MainActor func testCanonicallyEquivalentEditsPreserveTheirExactBytes() throws {
        try withTemporaryLibrary { url in
            let repository = try LibraryRepository(url: url)
            let id = try repository.createSheet(groupID: nil, body: "café")
            let store = LibraryStore(url: url)
            let body = "cafe\u{301}"
            store.updateBody(id, body: body)
            XCTAssertTrue(store.hasUnsavedChanges)
            XCTAssertTrue(store.save())
            XCTAssertEqual(Array(try XCTUnwrap(repository.sheets().first).body.utf8), Array(body.utf8))
        }
    }

    @MainActor func testStartupErrorsDoNotCreateOrOverwriteData() throws {
        try withTemporaryLibrary { url in
            let original = Data("Not a library".utf8)
            try original.write(to: url)
            let store = LibraryStore(url: url)
            XCTAssertNotNil(store.startupError)
            XCTAssertFalse(store.createProject(title: "Book"))
            XCTAssertFalse(store.newSheet())
            XCTAssertEqual(try Data(contentsOf: url), original)
        }
    }
}

@MainActor private func withTemporaryLibrary(_ body: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("QuillStoreTests-\(UUID())")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(directory.appendingPathComponent("Library.sqlite3"))
}

@MainActor private func withTemporaryLibrary(_ body: (URL) async throws -> Void) async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("QuillStoreTests-\(UUID())")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await body(directory.appendingPathComponent("Library.sqlite3"))
}

@MainActor private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(3))
    while !condition(), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(condition(), "Autosave did not complete in time", file: file, line: line)
}

private func executeSQL(_ sql: String, at url: URL) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        if let db { sqlite3_close(db) }
        throw LibraryError.database("Cannot open the test library.")
    }
    defer { sqlite3_close(db) }
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
        throw LibraryError.database(String(cString: sqlite3_errmsg(db)))
    }
}
