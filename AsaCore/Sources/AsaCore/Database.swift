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
        migrator.registerMigration("v2-usage") { db in
            // itemID は外部キーにしない（項目を消しても出来事は残す）
            try db.create(table: "usageEvent") { t in
                t.primaryKey("id", .text)
                t.column("kind", .text).notNull()
                t.column("itemID", .text)
                t.column("itemKind", .text)
                t.column("appBundleID", .text)
                t.column("at", .datetime).notNull()
                t.column("origin", .text)
                t.column("suggestionRank", .integer)
                t.column("suggestedTop3", .text).notNull().defaults(to: "[]")
            }
            try db.create(index: "usageEvent_on_at", on: "usageEvent", columns: ["at"])
            try db.create(index: "usageEvent_on_itemID", on: "usageEvent", columns: ["itemID"])
        }
        return migrator
    }
}
