import Foundation
import CSQLite

public enum LibraryError: LocalizedError {
    case database(String)
    case newerSchema(Int)

    public var errorDescription: String? {
        switch self {
        case .database(let message): return message
        case .newerSchema(let version): return "This library uses format \(version), which this version cannot open."
        }
    }
}

public final class LibraryRepository {
    private var db: OpaquePointer?
    public let url: URL
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "Cannot open the library."
            if let db { sqlite3_close(db) }
            db = nil
            throw LibraryError.database(message)
        }
        do {
            sqlite3_busy_timeout(db, 3000)
            let version = try query("PRAGMA user_version").first.flatMap { Int($0[0] ?? "") } ?? 0
            guard version <= 1 else { throw LibraryError.newerSchema(version) }
            try execute("PRAGMA foreign_keys = ON")
            try execute("PRAGMA journal_mode = WAL")
            try execute("PRAGMA synchronous = FULL")
            if version == 0 {
                try transaction {
                    // Version 1 matches the reference app's library format.
                    try execute("CREATE TABLE projects (id TEXT PRIMARY KEY, title TEXT NOT NULL, goal INTEGER NOT NULL DEFAULT 0, color TEXT NOT NULL)")
                    try execute("CREATE TABLE groups (id TEXT PRIMARY KEY, project_id TEXT NOT NULL REFERENCES projects(id), parent_id TEXT REFERENCES groups(id), title TEXT NOT NULL, is_extra INTEGER NOT NULL, position INTEGER NOT NULL)")
                    try execute("CREATE TABLE sheets (id TEXT PRIMARY KEY, group_id TEXT REFERENCES groups(id), body TEXT NOT NULL, position INTEGER NOT NULL, updated_at REAL NOT NULL, deleted_at REAL)")
                    try execute("CREATE INDEX sheets_group ON sheets(group_id, position)")
                    try execute("CREATE TABLE revisions (id INTEGER PRIMARY KEY, sheet_id TEXT NOT NULL REFERENCES sheets(id), body TEXT NOT NULL, created_at REAL NOT NULL)")
                    try execute("PRAGMA user_version = 1")
                }
            }
            guard try query("PRAGMA quick_check").first?.first == "ok" else {
                throw LibraryError.database("The library failed its integrity check.")
            }
        } catch {
            sqlite3_close(db)
            db = nil
            throw error
        }
    }

    deinit { if let db { sqlite3_close(db) } }

    public func projects() throws -> [Project] {
        try query("SELECT id, title, goal, color FROM projects ORDER BY rowid").map {
            Project(id: try uuid($0[0]), title: $0[1] ?? "", goal: Int($0[2] ?? "0") ?? 0, color: $0[3] ?? "purple")
        }
    }

    public func groups() throws -> [WritingGroup] {
        try query("SELECT id, project_id, parent_id, title, is_extra, position FROM groups ORDER BY position, rowid").map {
            WritingGroup(id: try uuid($0[0]), projectID: try uuid($0[1]), parentID: try $0[2].map { try uuid($0) }, title: $0[3] ?? "", isExtra: $0[4] == "1", position: Int($0[5] ?? "0") ?? 0)
        }
    }

    public func sheets() throws -> [Sheet] {
        try query("SELECT id, group_id, body, position, updated_at, deleted_at FROM sheets ORDER BY position, rowid").map {
            Sheet(id: try uuid($0[0]), groupID: try $0[1].map { try uuid($0) }, body: $0[2] ?? "", position: Int($0[3] ?? "0") ?? 0, updatedAt: Date(timeIntervalSince1970: Double($0[4] ?? "0") ?? 0), deletedAt: $0[5].flatMap(Double.init).map(Date.init(timeIntervalSince1970:)))
        }
    }

    @discardableResult public func createProject(title: String, goal: Int = 0) throws -> UUID {
        let id = UUID()
        try transaction {
            try execute("INSERT INTO projects VALUES (?, ?, ?, ?)", [id.uuidString, title, String(max(0, goal)), "purple"])
            try createGroup(projectID: id, title: "Draft")
            try createGroup(projectID: id, title: "Research", isExtra: true)
        }
        return id
    }

    @discardableResult public func createSheet(groupID: UUID?, body: String = "") throws -> UUID {
        let id = UUID()
        try execute("INSERT INTO sheets VALUES (?, ?, ?, (SELECT COALESCE(MAX(position), -1) + 1 FROM sheets), ?, NULL)", [id.uuidString, groupID?.uuidString, body, String(Date().timeIntervalSince1970)])
        return id
    }

    /// Insert the complete batch together, preserving the supplied order.
    public func createSheets(groupID: UUID?, bodies: [String]) throws -> [UUID] {
        guard !bodies.isEmpty else { return [] }
        return try transaction {
            try bodies.map { try createSheet(groupID: groupID, body: $0) }
        }
    }

    public func moveSheet(_ id: UUID, to groupID: UUID?) throws {
        try transaction {
            guard let row = try query("SELECT group_id FROM sheets WHERE id = ? AND deleted_at IS NULL", [id.uuidString]).first else {
                throw LibraryError.database("The sheet could not be moved because it is unavailable.")
            }
            guard row[0] != groupID?.uuidString else { return }
            try execute("UPDATE sheets SET group_id = ?, position = (SELECT COALESCE(MAX(position), -1) + 1 FROM sheets) WHERE id = ?", [groupID?.uuidString, id.uuidString])
        }
    }

    /// Commit the complete batch together, or preserve every previously saved body.
    public func saveBodies(_ bodies: [UUID: String], now: Date = Date()) throws {
        try transaction {
            for (id, body) in bodies.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
                guard let row = try query("SELECT body FROM sheets WHERE id = ? AND deleted_at IS NULL", [id.uuidString]).first else {
                    throw LibraryError.database("A sheet in this save could not be found. No changes were saved.")
                }
                // Canonically equivalent strings can still contain different source bytes.
                if let current = row[0], current.utf8.elementsEqual(body.utf8) { continue }
                try execute("UPDATE sheets SET body = ?, updated_at = ? WHERE id = ?", [body, String(now.timeIntervalSince1970), id.uuidString])
            }
        }
    }

    public func setTrashed(_ id: UUID, trashed: Bool, now: Date = Date()) throws {
        try transaction {
            guard let row = try query("SELECT deleted_at FROM sheets WHERE id = ?", [id.uuidString]).first else {
                throw LibraryError.database("The sheet could not be found.")
            }
            guard (row[0] != nil) != trashed else { return }
            try execute("UPDATE sheets SET deleted_at = ? WHERE id = ?", [trashed ? String(now.timeIntervalSince1970) : nil, id.uuidString])
        }
    }

    @discardableResult public func createGroup(projectID: UUID, title: String, isExtra: Bool = false) throws -> UUID {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw LibraryError.database("Enter a group name.") }
        let id = UUID()
        try execute("INSERT INTO groups VALUES (?, ?, NULL, ?, ?, (SELECT COALESCE(MAX(position), -1) + 1 FROM groups))", [id.uuidString, projectID.uuidString, title, isExtra ? "1" : "0"])
        return id
    }

    public func renameGroup(_ id: UUID, title: String) throws {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw LibraryError.database("Enter a group name.") }
        try execute("UPDATE groups SET title = ? WHERE id = ?", [title, id.uuidString])
        guard sqlite3_changes(db) == 1 else { throw LibraryError.database("The group could not be found.") }
    }

    /// Create a standalone snapshot, including committed pages still in the WAL.
    /// Backups use new file names so previous snapshots cannot be overwritten.
    public func backup(to destination: URL) throws {
        let files = FileManager.default
        let source = url.resolvingSymlinksInPath().standardizedFileURL
        let target = destination.resolvingSymlinksInPath().standardizedFileURL
        let reserved = [source.path, source.path + "-wal", source.path + "-shm", source.path + "-journal"]
        guard !reserved.contains(target.path), !files.fileExists(atPath: destination.path) else {
            throw LibraryError.database("Choose a new file name for the backup. Existing files are kept unchanged.")
        }
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(".quill-backup-\(UUID()).sqlite3")
        defer {
            for suffix in ["", "-wal", "-shm", "-journal"] {
                try? files.removeItem(atPath: temporary.path + suffix)
            }
        }
        try writeSnapshot(to: temporary)
        try files.moveItem(at: temporary, to: destination)
    }

    private func writeSnapshot(to destination: URL) throws {
        var output: OpaquePointer?
        guard sqlite3_open_v2(destination.path, &output, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            if let output { sqlite3_close(output) }
            throw LibraryError.database("Could not create the backup file.")
        }
        defer { sqlite3_close(output) }
        guard let backup = sqlite3_backup_init(output, "main", db, "main") else {
            throw LibraryError.database(String(cString: sqlite3_errmsg(output)))
        }
        let result = sqlite3_backup_step(backup, -1)
        let finished = sqlite3_backup_finish(backup)
        guard result == SQLITE_DONE, finished == SQLITE_OK else {
            throw LibraryError.database("Could not finish the backup. Please try again.")
        }
        // A backup must travel as one file, without journal sidecars.
        guard sqlite3_exec(output, "PRAGMA journal_mode = DELETE", nil, nil, nil) == SQLITE_OK else {
            throw LibraryError.database(String(cString: sqlite3_errmsg(output)))
        }
    }

    private func transaction<Result>(_ work: () throws -> Result) throws -> Result {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try work()
            try execute("COMMIT")
            return result
        }
        catch { try? execute("ROLLBACK"); throw error }
    }

    private func execute(_ sql: String, _ values: [String?] = []) throws {
        let statement = try prepare(sql, values)
        defer { sqlite3_finalize(statement) }
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE || result == SQLITE_ROW else { throw failure() }
    }

    private func query(_ sql: String, _ values: [String?] = []) throws -> [[String?]] {
        let statement = try prepare(sql, values)
        defer { sqlite3_finalize(statement) }
        var rows: [[String?]] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return rows }
            guard result == SQLITE_ROW else { throw failure() }
            rows.append((0..<sqlite3_column_count(statement)).map { index in
                guard let bytes = sqlite3_column_text(statement, index) else { return nil }
                let count = Int(sqlite3_column_bytes(statement, index))
                return String(decoding: UnsafeBufferPointer(start: bytes, count: count), as: UTF8.self)
            })
        }
    }

    private func prepare(_ sql: String, _ values: [String?]) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure() }
        for (index, value) in values.enumerated() {
            let result: Int32
            if let value {
                result = value.withCString { sqlite3_bind_text(statement, Int32(index + 1), $0, Int32(value.utf8.count), transient) }
            } else {
                result = sqlite3_bind_null(statement, Int32(index + 1))
            }
            if result != SQLITE_OK { sqlite3_finalize(statement); throw failure() }
        }
        return statement
    }

    private func failure() -> LibraryError { .database(String(cString: sqlite3_errmsg(db))) }

    private func uuid(_ text: String?) throws -> UUID {
        guard let text, let id = UUID(uuidString: text) else { throw LibraryError.database("The library contains an invalid identifier.") }
        return id
    }
}
