import Foundation
internal import GRDB

/// SQLite storage through GRDB, laid out as:
///
///     <directory>/history.sqlite   items and small representations
///     <directory>/blobs/<uuid>     images and large representations
///
/// A later SQLCipher build only changes how the `DatabasePool` is opened.
public final class GRDBClipStore: ClipStore {
    /// Representations at least this large, and every image, are stored as files.
    static let inlineLimit = 256 * 1024

    let db: DatabasePool
    private let blobDirectory: URL

    public init(directory: URL) throws {
        blobDirectory = directory.appendingPathComponent("blobs", isDirectory: true)
        try FileManager.default.createDirectory(at: blobDirectory, withIntermediateDirectories: true)
        db = try DatabasePool(path: directory.appendingPathComponent("history.sqlite").path)
        try Self.migrator.migrate(db)
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "item") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("kind", .text).notNull()
                t.column("contentHash", .text).notNull().unique()
                t.column("preview", .text).notNull()
                t.column("searchText", .text).notNull()
                t.column("sourceBundleID", .text)
                t.column("createdAt", .datetime).notNull()
                t.column("lastUsedAt", .datetime).notNull().indexed()
                t.column("isPinned", .boolean).notNull().defaults(to: false)
                t.column("byteSize", .integer).notNull()
            }
            try db.create(table: "representation") { t in
                t.column("itemId", .integer).notNull()
                    .references("item", onDelete: .cascade)
                t.column("type", .text).notNull()
                // Exactly one of `data` (inline) or `fileName` (under blobs/) is set.
                t.column("data", .blob)
                t.column("fileName", .text)
                t.primaryKey(["itemId", "type"])
            }
            // Full-text index over item.searchText, kept in sync by triggers.
            try db.create(virtualTable: "item_ft", using: FTS5()) { t in
                t.synchronize(withTable: "item")
                t.tokenizer = .unicode61(diacritics: .remove)
                t.column("searchText")
            }
        }
        return migrator
    }

    public func insert(_ clip: NewClip) throws -> ClipItem.ID {
        // Write blob files first; if the database insert fails, remove them again.
        var files: [PasteboardType: String] = [:]
        do {
            for (type, data) in clip.representations where type == .png || data.count >= Self.inlineLimit {
                let name = UUID().uuidString
                try data.write(to: blobDirectory.appendingPathComponent(name), options: .atomic)
                files[type] = name
            }
            return try db.write { db in
                try db.execute(
                    sql: """
                        INSERT INTO item (kind, contentHash, preview, searchText, sourceBundleID,
                                          createdAt, lastUsedAt, isPinned, byteSize)
                        VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)
                        """,
                    arguments: [clip.kind.rawValue, clip.contentHash, clip.preview, clip.searchText,
                                clip.sourceBundleID, clip.createdAt, clip.createdAt,
                                clip.representations.values.reduce(0) { $0 + $1.count }])
                let id = db.lastInsertedRowID
                for (type, data) in clip.representations {
                    let fileName = files[type]
                    try db.execute(
                        sql: "INSERT INTO representation (itemId, type, data, fileName) VALUES (?, ?, ?, ?)",
                        arguments: [id, type.rawValue, fileName == nil ? data : nil, fileName])
                }
                return id
            }
        } catch {
            removeBlobs(Array(files.values))
            throw error
        }
    }

    public func recent(limit: Int) throws -> [ClipItem] {
        try db.read { db in
            try Row.fetchAll(
                db,
                sql: "SELECT * FROM item ORDER BY isPinned DESC, lastUsedAt DESC, id DESC LIMIT ?",
                arguments: [limit]
            ).map(ClipItem.init(row:))
        }
    }

    public func search(_ query: String, limit: Int) throws -> [ClipItem] {
        guard let pattern = FTS5Pattern(matchingAllPrefixesIn: query) else { return [] }
        return try db.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT item.* FROM item
                    JOIN item_ft ON item_ft.rowid = item.id
                    WHERE item_ft MATCH ?
                    ORDER BY item.isPinned DESC, item.lastUsedAt DESC, item.id DESC
                    LIMIT ?
                    """,
                arguments: [pattern, limit]
            ).map(ClipItem.init(row:))
        }
    }

    public func itemID(withHash hash: String) throws -> ClipItem.ID? {
        try db.read { db in
            try ClipItem.ID.fetchOne(db, sql: "SELECT id FROM item WHERE contentHash = ?", arguments: [hash])
        }
    }

    public func touch(_ id: ClipItem.ID, at date: Date) throws {
        try db.write { db in
            try db.execute(sql: "UPDATE item SET lastUsedAt = ? WHERE id = ?", arguments: [date, id])
        }
    }

    public func delete(_ ids: [ClipItem.ID]) throws {
        guard !ids.isEmpty else { return }
        let fileNames: [String] = try db.write { db in
            let names = try String.fetchAll(
                db,
                sql: "SELECT fileName FROM representation WHERE fileName IS NOT NULL AND itemId IN \(Self.placeholders(ids.count))",
                arguments: StatementArguments(ids))
            try db.execute(sql: "DELETE FROM item WHERE id IN \(Self.placeholders(ids.count))", arguments: StatementArguments(ids))
            return names
        }
        removeBlobs(fileNames)
    }

    private static func placeholders(_ count: Int) -> String {
        "(" + Array(repeating: "?", count: count).joined(separator: ",") + ")"
    }

    public func setPinned(_ id: ClipItem.ID, _ pinned: Bool) throws {
        try db.write { db in
            try db.execute(sql: "UPDATE item SET isPinned = ? WHERE id = ?", arguments: [pinned, id])
        }
    }

    public func text(for id: ClipItem.ID) throws -> String? {
        try db.read { db in
            try String.fetchOne(db, sql: "SELECT searchText FROM item WHERE id = ?", arguments: [id])
        }
    }

    public func representations(for id: ClipItem.ID) throws -> [PasteboardType: Data]? {
        let rows: [Row]? = try db.read { db in
            guard try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM item WHERE id = ?)", arguments: [id]) == true
            else { return nil }
            return try Row.fetchAll(db, sql: "SELECT type, data, fileName FROM representation WHERE itemId = ?", arguments: [id])
        }
        guard let rows else { return nil }
        var result: [PasteboardType: Data] = [:]
        for row in rows {
            let type = PasteboardType(row["type"] as String)
            if let fileName: String = row["fileName"] {
                result[type] = try Data(contentsOf: blobDirectory.appendingPathComponent(fileName))
            } else {
                result[type] = row["data"]
            }
        }
        return result
    }

    private func removeBlobs(_ names: [String]) {
        for name in names {
            try? FileManager.default.removeItem(at: blobDirectory.appendingPathComponent(name))
        }
    }
}

extension ClipItem {
    init(row: Row) {
        self.init(
            id: row["id"],
            kind: ClipKind(rawValue: row["kind"]) ?? .text,
            preview: row["preview"],
            sourceBundleID: row["sourceBundleID"],
            createdAt: row["createdAt"],
            lastUsedAt: row["lastUsedAt"],
            isPinned: row["isPinned"],
            byteSize: row["byteSize"])
    }
}
