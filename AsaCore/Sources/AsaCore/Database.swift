import Foundation
import GRDB

public final class AsaDatabase: Sendable {
    public let queue: DatabaseQueue

    public init(path: String) throws {
        queue = try DatabaseQueue(path: path)
        try Self.migrator().migrate(queue)
    }

    private init(queue: DatabaseQueue) throws {
        self.queue = queue
        try Self.migrator().migrate(queue)
    }

    public static func inMemory() throws -> AsaDatabase {
        try AsaDatabase(queue: DatabaseQueue())
    }

    /// 後続タスクはここに registerMigration を追記する（既存の名前は変えない）
    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1-items") { db in
            try db.create(table: "item") { t in
                t.primaryKey("id", .text)
                t.column("kind", .text).notNull()
                t.column("plainText", .text)
                t.column("payloadPath", .text).notNull()
                t.column("thumbPath", .text)
                t.column("contentHash", .text).notNull().unique()
                t.column("byteSize", .integer).notNull()
                t.column("sourceAppBundleID", .text)
                t.column("createdAt", .datetime).notNull()
                t.column("lastCopiedAt", .datetime).notNull()
                t.column("lastUsedAt", .datetime)
                t.column("pinned", .boolean).notNull().defaults(to: false)
            }
            try db.create(index: "item_on_lastCopiedAt", on: "item", columns: ["lastCopiedAt"])
        }
        return migrator
    }
}
