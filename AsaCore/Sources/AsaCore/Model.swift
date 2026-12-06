import Foundation

public struct PasteboardSnapshot: Codable, Sendable, Equatable {
    /// pasteboard item ごとに UTI → データ
    public var items: [[String: Data]]

    public init(items: [[String: Data]]) {
        self.items = items
    }

    public func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }

    public static func decoded(from data: Data) throws -> PasteboardSnapshot {
        try PropertyListDecoder().decode(PasteboardSnapshot.self, from: data)
    }

    /// どれかの item がその型を持つか
    public func contains(type: String) -> Bool {
        items.contains { $0[type] != nil }
    }
}

public enum ItemKind: String, Codable, Sendable {
    case text, image
}

public enum ItemFilter: Sendable {
    case all, text, image
}

public struct ClipItem: Sendable, Equatable, Identifiable {
    public var id: UUID
    public var kind: ItemKind
    public var plainText: String?
    public var payloadPath: String
    public var thumbPath: String?
    public var contentHash: String
    public var byteSize: Int
    public var sourceAppBundleID: String?
    public var createdAt: Date
    public var lastCopiedAt: Date
    public var lastUsedAt: Date?
    public var pinned: Bool

    public init(
        id: UUID = UUID(), kind: ItemKind, plainText: String? = nil,
        payloadPath: String, thumbPath: String? = nil, contentHash: String,
        byteSize: Int, sourceAppBundleID: String? = nil,
        createdAt: Date, lastCopiedAt: Date, lastUsedAt: Date? = nil, pinned: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.plainText = plainText
        self.payloadPath = payloadPath
        self.thumbPath = thumbPath
        self.contentHash = contentHash
        self.byteSize = byteSize
        self.sourceAppBundleID = sourceAppBundleID
        self.createdAt = createdAt
        self.lastCopiedAt = lastCopiedAt
        self.lastUsedAt = lastUsedAt
        self.pinned = pinned
    }
}
