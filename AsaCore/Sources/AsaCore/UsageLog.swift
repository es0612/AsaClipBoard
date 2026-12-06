import Foundation
import GRDB

public enum UsageEventKind: String, Codable, Sendable { case copy, paste, panelOpen }
public enum PasteOrigin: String, Codable, Sendable { case pin, history, shelf, suggestion }

public struct UsageEvent: Sendable, Equatable {
    public var id: UUID
    public var kind: UsageEventKind
    public var itemID: UUID?
    /// 出来事の時点の項目の種類（画像は期限で消えるので、後から突き合わせられない）
    public var itemKind: ItemKind?
    public var appBundleID: String?
    public var at: Date
    public var origin: PasteOrigin?
    public var suggestionRank: Int?
    /// v0.1 では常に空配列
    public var suggestedTop3: [UUID]

    public init(
        id: UUID = UUID(), kind: UsageEventKind, itemID: UUID? = nil, itemKind: ItemKind? = nil,
        appBundleID: String? = nil, at: Date, origin: PasteOrigin? = nil,
        suggestionRank: Int? = nil, suggestedTop3: [UUID] = []
    ) {
        self.id = id
        self.kind = kind
        self.itemID = itemID
        self.itemKind = itemKind
        self.appBundleID = appBundleID
        self.at = at
        self.origin = origin
        self.suggestionRank = suggestionRank
        self.suggestedTop3 = suggestedTop3
    }
}

extension UsageEvent: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "usageEvent"

    public init(row: Row) throws {
        let idString: String = row["id"]
        let itemIDString: String? = row["itemID"]
        let kindString: String = row["kind"]
        let itemKindString: String? = row["itemKind"]
        let originString: String? = row["origin"]
        let top3Json: String = row["suggestedTop3"]
        let top3 = (try? JSONDecoder().decode([UUID].self, from: Data(top3Json.utf8))) ?? []
        self.init(
            id: UUID(uuidString: idString) ?? UUID(),
            kind: UsageEventKind(rawValue: kindString) ?? .copy,
            itemID: itemIDString.flatMap { UUID(uuidString: $0) },
            itemKind: itemKindString.flatMap { ItemKind(rawValue: $0) },
            appBundleID: row["appBundleID"], at: row["at"],
            origin: originString.flatMap { PasteOrigin(rawValue: $0) },
            suggestionRank: row["suggestionRank"], suggestedTop3: top3)
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id.uuidString
        container["kind"] = kind.rawValue
        container["itemID"] = itemID?.uuidString
        container["itemKind"] = itemKind?.rawValue
        container["appBundleID"] = appBundleID
        container["at"] = at
        container["origin"] = origin?.rawValue
        container["suggestionRank"] = suggestionRank
        container["suggestedTop3"] = String(decoding: try JSONEncoder().encode(suggestedTop3), as: UTF8.self)
    }
}

public final class UsageLog: Sendable {
    private let db: AsaDatabase

    public init(db: AsaDatabase) {
        self.db = db
    }

    public func record(_ e: UsageEvent) throws {
        try db.queue.write { db in try e.insert(db) }
    }

    /// from 以上 to 未満。nil の条件は絞らない
    public func count(
        kind: UsageEventKind, origin: PasteOrigin?, itemKind: ItemKind?, from: Date, to: Date
    ) throws -> Int {
        try db.queue.read { db in
            var request = UsageEvent.all()
                .filter(Column("kind") == kind.rawValue)
                .filter(Column("at") >= from && Column("at") < to)
            if let origin { request = request.filter(Column("origin") == origin.rawValue) }
            if let itemKind { request = request.filter(Column("itemKind") == itemKind.rawValue) }
            return try request.fetchCount(db)
        }
    }

    /// at の古い順
    public func events(itemID: UUID) throws -> [UsageEvent] {
        try db.queue.read { db in
            try UsageEvent.filter(Column("itemID") == itemID.uuidString)
                .order(Column("at").asc)
                .fetchAll(db)
        }
    }
}
