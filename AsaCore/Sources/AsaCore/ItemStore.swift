import CryptoKit
import Foundation
import GRDB

public enum ContentHash {
    public static func of(text: String) -> String { of(data: Data(text.utf8)) }

    public static func of(data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

public struct ItemDraft: Sendable {
    public var kind: ItemKind
    public var plainText: String?
    public var contentHash: String
    public var payloadPath: String
    public var thumbPath: String?
    public var byteSize: Int
    public var sourceAppBundleID: String?

    public init(
        kind: ItemKind, plainText: String?, contentHash: String,
        payloadPath: String, thumbPath: String?, byteSize: Int, sourceAppBundleID: String?
    ) {
        self.kind = kind
        self.plainText = plainText
        self.contentHash = contentHash
        self.payloadPath = payloadPath
        self.thumbPath = thumbPath
        self.byteSize = byteSize
        self.sourceAppBundleID = sourceAppBundleID
    }
}

extension ClipItem: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "item"

    public init(row: Row) throws {
        let idString: String = row["id"]
        self.init(
            id: UUID(uuidString: idString) ?? UUID(), kind: ItemKind(rawValue: row["kind"]) ?? .text,
            plainText: row["plainText"], payloadPath: row["payloadPath"],
            thumbPath: row["thumbPath"], contentHash: row["contentHash"],
            byteSize: row["byteSize"], sourceAppBundleID: row["sourceAppBundleID"],
            createdAt: row["createdAt"], lastCopiedAt: row["lastCopiedAt"],
            lastUsedAt: row["lastUsedAt"], pinned: row["pinned"])
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id.uuidString
        container["kind"] = kind.rawValue
        container["plainText"] = plainText
        container["payloadPath"] = payloadPath
        container["thumbPath"] = thumbPath
        container["contentHash"] = contentHash
        container["byteSize"] = byteSize
        container["sourceAppBundleID"] = sourceAppBundleID
        container["createdAt"] = createdAt
        container["lastCopiedAt"] = lastCopiedAt
        container["lastUsedAt"] = lastUsedAt
        container["pinned"] = pinned
    }
}

public final class ItemStore: Sendable {
    private let db: AsaDatabase

    public init(db: AsaDatabase) {
        self.db = db
    }

    /// 同じ contentHash なら lastCopiedAt だけ更新して既存行を返す
    public func upsert(_ d: ItemDraft, at: Date) throws -> (item: ClipItem, isNew: Bool) {
        try db.queue.write { db in
            if var existing = try ClipItem.filter(Column("contentHash") == d.contentHash).fetchOne(db) {
                existing.lastCopiedAt = at
                try existing.update(db, columns: ["lastCopiedAt"])
                return (existing, false)
            }
            let item = ClipItem(
                kind: d.kind, plainText: d.plainText, payloadPath: d.payloadPath,
                thumbPath: d.thumbPath, contentHash: d.contentHash, byteSize: d.byteSize,
                sourceAppBundleID: d.sourceAppBundleID, createdAt: at, lastCopiedAt: at)
            try item.insert(db)
            return (item, true)
        }
    }

    public func find(hash: String) throws -> ClipItem? {
        try db.queue.read { db in
            try ClipItem.filter(Column("contentHash") == hash).fetchOne(db)
        }
    }

    public func item(_ id: UUID) throws -> ClipItem? {
        try db.queue.read { db in try ClipItem.fetchOne(db, key: id.uuidString) }
    }

    /// pinned 先頭、次に lastCopiedAt の新しい順。query 指定時は text のみ plainText の部分一致
    public func list(filter: ItemFilter, query: String?, limit: Int) throws -> [ClipItem] {
        try db.queue.read { db in
            var request = ClipItem.all()
            switch filter {
            case .all: break
            case .text: request = request.filter(Column("kind") == ItemKind.text.rawValue)
            case .image: request = request.filter(Column("kind") == ItemKind.image.rawValue)
            }
            if let query, !query.isEmpty {
                let escaped = query
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "%", with: "\\%")
                    .replacingOccurrences(of: "_", with: "\\_")
                request = request
                    .filter(Column("kind") == ItemKind.text.rawValue)
                    .filter(sql: "plainText LIKE '%' || ? || '%' ESCAPE '\\'", arguments: [escaped])
            }
            return try request
                .order(Column("pinned").desc, Column("lastCopiedAt").desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    public func setPinned(_ id: UUID, _ pinned: Bool) throws {
        try db.queue.write { db in
            try db.execute(sql: "UPDATE item SET pinned = ? WHERE id = ?", arguments: [pinned, id.uuidString])
        }
    }

    /// lastUsedAt と lastCopiedAt を at にする（一覧の先頭に上がる）
    public func markUsed(_ id: UUID, at: Date) throws {
        try db.queue.write { db in
            try db.execute(
                sql: "UPDATE item SET lastUsedAt = ?, lastCopiedAt = ? WHERE id = ?",
                arguments: [at, at, id.uuidString])
        }
    }

    /// 消した行を返す（ファイルの削除は呼び手が行う）
    public func delete(_ id: UUID) throws -> ClipItem? {
        try db.queue.write { db in
            guard let item = try ClipItem.fetchOne(db, key: id.uuidString) else { return nil }
            _ = try ClipItem.deleteOne(db, key: id.uuidString)
            return item
        }
    }

    /// Retention 用。pinned を含む全画像を lastCopiedAt の古い順で返す
    public func images() throws -> [ClipItem] {
        try db.queue.read { db in
            try ClipItem
                .filter(Column("kind") == ItemKind.image.rawValue)
                .order(Column("lastCopiedAt").asc)
                .fetchAll(db)
        }
    }
}
