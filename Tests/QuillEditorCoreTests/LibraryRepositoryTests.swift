import Foundation
import CSQLite
import XCTest
import QuillEditorCore

final class LibraryRepositoryTests: XCTestCase {
    func testSheetBatchPreservesOrderAndExactText() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createProject(title: "Book")
        let group = try XCTUnwrap(repository.groups().first)
        _ = try repository.createSheet(groupID: group.id, body: "Existing")
        let bodies = ["# Żółć 👩🏽‍💻\n\ncafe\u{301}\0Last line", "", "Third file"]
        let ids = try repository.createSheets(groupID: group.id, bodies: bodies)
        let imported = Array(try LibraryRepository(url: url).sheets().dropFirst())
        XCTAssertEqual(imported.map(\.id), ids)
        XCTAssertEqual(imported.map(\.position), [1, 2, 3])
        XCTAssertTrue(imported.allSatisfy { $0.groupID == group.id })
        XCTAssertEqual(imported.map { Array($0.body.utf8) }, bodies.map { Array($0.utf8) })
    }

    func testFailedSheetBatchRollsBackEarlierInserts() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createSheet(groupID: nil, body: "Existing")
        let original = try repository.sheets()
        var raw: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &raw), SQLITE_OK)
        defer { sqlite3_close(raw) }
        XCTAssertEqual(sqlite3_exec(raw, "CREATE TRIGGER reject_import BEFORE INSERT ON sheets WHEN NEW.body = 'Reject' BEGIN SELECT RAISE(FAIL, 'Injected import failure'); END", nil, nil, nil), SQLITE_OK)
        XCTAssertThrowsError(try repository.createSheets(groupID: nil, bodies: ["First file", "Reject"]))
        XCTAssertEqual(try repository.sheets(), original)
        XCTAssertEqual(try repository.createSheets(groupID: nil, bodies: []), [])
    }

    func testBackupIncludesCommittedWALDataAndTravelsAsOneFile() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createProject(title: "Book")
        let group = try XCTUnwrap(repository.groups().first)
        let id = try repository.createSheet(groupID: group.id)
        let body = "# Żółć 👩🏽‍💻\n\ncafe\u{301}\0Latest edit"
        try repository.saveBodies([id: body])
        let removed = try repository.createSheet(groupID: nil, body: "In Trash")
        try repository.setTrashed(removed, trashed: true)
        XCTAssertGreaterThan(try Data(contentsOf: URL(fileURLWithPath: url.path + "-wal")).count, 0)
        let backup = directory.appendingPathComponent("Backup.sqlite3")
        try repository.backup(to: backup)
        XCTAssertFalse(FileManager.default.fileExists(atPath: backup.path + "-wal"))
        let copy = directory.appendingPathComponent("Moved.sqlite3")
        try FileManager.default.copyItem(at: backup, to: copy)
        let reopened = try LibraryRepository(url: copy)
        XCTAssertEqual(try reopened.projects(), try repository.projects())
        XCTAssertEqual(try reopened.groups(), try repository.groups())
        XCTAssertEqual(try reopened.sheets(), try repository.sheets())
        XCTAssertEqual(Array(try XCTUnwrap(reopened.sheets().first).body.utf8), Array(body.utf8))
    }

    func testBackupNeverOverwritesExistingFilesOrTheLiveLibrary() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createSheet(groupID: nil, body: "Keep me")
        let original = try repository.sheets()
        let backup = directory.appendingPathComponent("Existing.sqlite3")
        let bytes = Data("Previous backup".utf8)
        try bytes.write(to: backup)
        XCTAssertThrowsError(try repository.backup(to: backup))
        XCTAssertEqual(try Data(contentsOf: backup), bytes)
        for suffix in ["", "-wal", "-shm", "-journal"] {
            XCTAssertThrowsError(try repository.backup(to: URL(fileURLWithPath: url.path + suffix)))
        }
        let alias = directory.appendingPathComponent("Alias.sqlite3")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: url)
        XCTAssertThrowsError(try repository.backup(to: alias))
        XCTAssertEqual(try repository.sheets(), original)
    }

    func testFailedBackupLeavesNoPartialFiles() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createSheet(groupID: nil, body: "Keep me")
        let backup = directory.appendingPathComponent("Missing/Backup.sqlite3")
        XCTAssertThrowsError(try repository.backup(to: backup))
        XCTAssertFalse(FileManager.default.fileExists(atPath: backup.path))
        XCTAssertEqual(try repository.sheets().first?.body, "Keep me")
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: directory.path).contains { $0.hasPrefix(".quill-backup-") })
    }

    func testRenamingAGroupPreservesItsIdentityAndSheets() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createProject(title: "Book")
        let group = try XCTUnwrap(repository.groups().last)
        _ = try repository.createSheet(groupID: group.id, body: "# Żółć\0cafe\u{301}")
        let sheets = try repository.sheets()
        let title = "Notes'; DROP TABLE sheets; --"
        try repository.renameGroup(group.id, title: "  \(title)  ")
        var expected = group
        expected.title = title
        XCTAssertEqual(try LibraryRepository(url: url).groups().last, expected)
        XCTAssertEqual(try repository.sheets(), sheets)
        XCTAssertThrowsError(try repository.renameGroup(group.id, title: "  \n "))
        XCTAssertThrowsError(try repository.renameGroup(UUID(), title: "Missing"))
        XCTAssertEqual(try repository.groups().last, expected)
    }

    func testTrashAndRestoreKeepTheBodyGroupAndOrder() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createProject(title: "Book")
        let group = try XCTUnwrap(repository.groups().first)
        let id = try repository.createSheet(groupID: group.id, body: "# Żółć\0cafe\u{301}")
        let original = try XCTUnwrap(repository.sheets().first)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try repository.setTrashed(id, trashed: true, now: now)
        XCTAssertEqual(try LibraryRepository(url: url).sheets().first?.deletedAt, now)
        XCTAssertThrowsError(try repository.saveBodies([id: "Overwrite Trash"]))
        XCTAssertThrowsError(try repository.moveSheet(id, to: nil))
        try repository.setTrashed(id, trashed: true, now: now.addingTimeInterval(60))
        XCTAssertEqual(try repository.sheets().first?.deletedAt, now)
        try repository.setTrashed(id, trashed: false)
        let restored = try XCTUnwrap(repository.sheets().first)
        XCTAssertEqual(restored, original)
        XCTAssertEqual(Array(restored.body.utf8), Array(original.body.utf8))
        XCTAssertThrowsError(try repository.setTrashed(UUID(), trashed: true))
    }

    func testMovingSheetsPreservesTextAndRejectsInvalidDestinations() throws {
        let repository = try LibraryRepository(url: url)
        _ = try repository.createProject(title: "Book")
        let group = try XCTUnwrap(repository.groups().first)
        let body = "# Żółć\n\ncafe\u{301}\0👩🏽‍💻"
        let id = try repository.createSheet(groupID: nil, body: body)
        _ = try repository.createSheet(groupID: group.id, body: "First in group")
        let original = try XCTUnwrap(repository.sheets().first { $0.id == id })
        try repository.moveSheet(id, to: group.id)
        let moved = try XCTUnwrap(LibraryRepository(url: url).sheets().last)
        XCTAssertEqual(moved.id, id)
        XCTAssertEqual(moved.groupID, group.id)
        XCTAssertEqual(Array(moved.body.utf8), Array(body.utf8))
        XCTAssertEqual(moved.updatedAt, original.updatedAt)
        try repository.moveSheet(id, to: group.id)
        XCTAssertEqual(try repository.sheets().last, moved)
        XCTAssertThrowsError(try repository.moveSheet(id, to: UUID()))
        XCTAssertThrowsError(try repository.moveSheet(UUID(), to: group.id))
        XCTAssertEqual(try repository.sheets().last, moved)
        try repository.moveSheet(id, to: nil)
        XCTAssertNil(try repository.sheets().last?.groupID)
    }

    func testInvalidGroupsDoNotLeaveOrphanedRows() throws {
        let repository = try LibraryRepository(url: url)
        XCTAssertThrowsError(try repository.createGroup(projectID: UUID(), title: "Orphan"))
        let projectID = try repository.createProject(title: "Book")
        XCTAssertThrowsError(try repository.createGroup(projectID: projectID, title: "  \n "))
        XCTAssertEqual(try repository.groups().map(\.title), ["Draft", "Research"])
    }

    private var directory: URL!
    private var url: URL { directory.appendingPathComponent("Library.sqlite3") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("QuillCoreTests-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    func testFreshLibrariesStartEmpty() throws {
        let repository = try LibraryRepository(url: url)
        XCTAssertTrue(try repository.projects().isEmpty)
        XCTAssertTrue(try repository.groups().isEmpty)
        XCTAssertTrue(try repository.sheets().isEmpty)
    }

    func testProjectAndDefaultGroupsSurviveReopening() throws {
        let title = "Żółć's book'; DROP TABLE sheets; --"
        var projectID: UUID!
        var originalGroups: [WritingGroup] = []
        do {
            let repository = try LibraryRepository(url: url)
            projectID = try repository.createProject(title: title, goal: 10000)
            originalGroups = try repository.groups()
        }
        let reopened = try LibraryRepository(url: url)
        let project = try XCTUnwrap(reopened.projects().first)
        XCTAssertEqual(project.id, projectID)
        XCTAssertEqual(project.title, title)
        XCTAssertEqual(project.goal, 10000)
        XCTAssertEqual(project.color, "purple")
        XCTAssertEqual(try reopened.groups(), originalGroups)
        XCTAssertEqual(originalGroups.map(\.title), ["Draft", "Research"])
        XCTAssertEqual(originalGroups.map(\.isExtra), [false, true])
        XCTAssertTrue(originalGroups.allSatisfy { $0.projectID == projectID && $0.parentID == nil })
        XCTAssertTrue(try reopened.sheets().isEmpty)
    }

    func testGroupedAndInboxSheetsPreserveExactUnicodeAndOrdering() throws {
        let body = "# Żółć 👩🏽‍💻\n\ncafe\u{301} 日本語\0After a null."
        var ids: [UUID] = []
        var groupID: UUID!
        do {
            let repository = try LibraryRepository(url: url)
            _ = try repository.createProject(title: "Book")
            groupID = try XCTUnwrap(repository.groups().first { !$0.isExtra }?.id)
            ids.append(try repository.createSheet(groupID: groupID, body: body))
            ids.append(try repository.createSheet(groupID: nil, body: "Inbox"))
            ids.append(try repository.createSheet(groupID: groupID, body: "Last"))
        }
        let sheets = try LibraryRepository(url: url).sheets()
        XCTAssertEqual(sheets.map(\.id), ids)
        XCTAssertEqual(sheets.map(\.position), [0, 1, 2])
        XCTAssertEqual(sheets.first?.groupID, groupID)
        XCTAssertNil(sheets[1].groupID)
        XCTAssertEqual(Array(try XCTUnwrap(sheets.first).body.utf8), Array(body.utf8))
    }

    func testBatchSavesPersistAcrossReopening() throws {
        var ids: [UUID] = []
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        do {
            let repository = try LibraryRepository(url: url)
            ids = try (0..<2).map { _ in try repository.createSheet(groupID: nil) }
            try repository.saveBodies([ids[0]: "First edit", ids[1]: "Second edit"], now: now)
        }
        let sheets = try LibraryRepository(url: url).sheets()
        XCTAssertEqual(sheets.map(\.body), ["First edit", "Second edit"])
        XCTAssertTrue(sheets.allSatisfy { $0.updatedAt == now })
    }

    func testFailedBatchRollsBackEarlierUpdates() throws {
        let repository = try LibraryRepository(url: url)
        let id = try repository.createSheet(groupID: nil, body: "original")
        let original = try repository.sheets()
        // The missing ID sorts after a generated UUID, so an UPDATE happens before the failure.
        let missing = UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")!
        XCTAssertThrowsError(try repository.saveBodies([id: "changed", missing: "missing"]))
        XCTAssertEqual(try repository.sheets(), original)
    }

    func testTextNormalizationChangesAreSavedButIdenticalBytesKeepTheirTimestamp() throws {
        let repository = try LibraryRepository(url: url)
        let id = try repository.createSheet(groupID: nil, body: "café")
        let body = "cafe\u{301}"
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try repository.saveBodies([id: body], now: now)
        let updated = try XCTUnwrap(repository.sheets().first)
        XCTAssertEqual(Array(updated.body.utf8), Array(body.utf8))
        XCTAssertEqual(updated.updatedAt, now)
        try repository.saveBodies([id: body], now: now.addingTimeInterval(60))
        XCTAssertEqual(try repository.sheets().first?.updatedAt, now)
    }

    func testMissingGroupsCannotCreateOrphanedSheets() throws {
        let repository = try LibraryRepository(url: url)
        XCTAssertThrowsError(try repository.createSheet(groupID: UUID(), body: "Keep me"))
        XCTAssertTrue(try repository.sheets().isEmpty)
    }

    func testNewerSchemasAreRejectedWithoutChangingTheFile() throws {
        var raw: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &raw), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(raw, "PRAGMA user_version = 99", nil, nil, nil), SQLITE_OK)
        sqlite3_close(raw)
        let original = try Data(contentsOf: url)
        XCTAssertThrowsError(try LibraryRepository(url: url)) { error in
            guard case LibraryError.newerSchema(99) = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    func testCorruptFilesAreNotOverwritten() throws {
        let original = Data("This is not a SQLite library".utf8)
        try original.write(to: url)
        XCTAssertThrowsError(try LibraryRepository(url: url))
        XCTAssertEqual(try Data(contentsOf: url), original)
    }
}
