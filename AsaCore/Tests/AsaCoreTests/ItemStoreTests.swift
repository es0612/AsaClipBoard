import Foundation
import Testing
@testable import AsaCore

struct ItemStoreTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    var t1: Date { t0.addingTimeInterval(60) }
    var t2: Date { t0.addingTimeInterval(120) }

    func draft(_ text: String, kind: ItemKind = .text, hash: String? = nil) -> ItemDraft {
        ItemDraft(
            kind: kind, plainText: kind == .text ? text : nil,
            contentHash: hash ?? ContentHash.of(text: text),
            payloadPath: "blobs/\(UUID().uuidString).plist", thumbPath: nil,
            byteSize: text.utf8.count, sourceAppBundleID: nil)
    }

    func makeStore() throws -> ItemStore {
        ItemStore(db: try AsaDatabase.inMemory())
    }

    @Test func upsertSameHashDoesNotDuplicate() throws {
        let store = try makeStore()
        let first = try store.upsert(draft("hello"), at: t0)
        let second = try store.upsert(draft("hello"), at: t1)
        #expect(first.isNew)
        #expect(!second.isNew)
        #expect(second.item.id == first.item.id)
        let all = try store.list(filter: .all, query: nil, limit: 100)
        #expect(all.count == 1)
        #expect(all[0].lastCopiedAt == t1)
        #expect(all[0].createdAt == t0)
    }

    @Test func listOrdersPinnedFirstThenRecent() throws {
        let store = try makeStore()
        let a = try store.upsert(draft("A"), at: t0).item
        let b = try store.upsert(draft("B"), at: t1).item
        let c = try store.upsert(draft("C"), at: t2).item
        try store.setPinned(a.id, true)
        let ids = try store.list(filter: .all, query: nil, limit: 100).map(\.id)
        #expect(ids == [a.id, c.id, b.id])
    }

    @Test func listFiltersByKind() throws {
        let store = try makeStore()
        _ = try store.upsert(draft("one"), at: t0)
        _ = try store.upsert(draft("two"), at: t1)
        _ = try store.upsert(draft("img", kind: .image, hash: "imghash"), at: t2)
        #expect(try store.list(filter: .image, query: nil, limit: 100).count == 1)
        #expect(try store.list(filter: .text, query: nil, limit: 100).count == 2)
    }

    @Test func searchMatchesJapaneseSubstring() throws {
        let store = try makeStore()
        _ = try store.upsert(draft("PRのレビューお願いします"), at: t0)
        #expect(try store.list(filter: .all, query: "レビュー", limit: 100).count == 1)
        #expect(try store.list(filter: .all, query: "請求", limit: 100).count == 0)
    }

    @Test func searchIgnoresImages() throws {
        let store = try makeStore()
        _ = try store.upsert(draft("レビュー text"), at: t0)
        _ = try store.upsert(draft("img", kind: .image, hash: "imghash"), at: t1)
        let result = try store.list(filter: .all, query: "img", limit: 100)
        #expect(result.allSatisfy { $0.kind == .text })
        #expect(result.isEmpty)
    }

    @Test func markUsedMovesToTop() throws {
        let store = try makeStore()
        let a = try store.upsert(draft("A"), at: t0).item
        let b = try store.upsert(draft("B"), at: t1).item
        try store.markUsed(a.id, at: t2)
        let list = try store.list(filter: .all, query: nil, limit: 100)
        #expect(list.map(\.id) == [a.id, b.id])
        #expect(list[0].lastUsedAt == t2)
    }

    @Test func deleteReturnsRemovedItem() throws {
        let store = try makeStore()
        let a = try store.upsert(draft("A"), at: t0).item
        let removed = try store.delete(a.id)
        #expect(try store.item(a.id) == nil)
        #expect(removed?.payloadPath == a.payloadPath)
        #expect(try store.delete(a.id) == nil)
    }

    @Test func reopenFileDatabaseKeepsItems() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("asa.sqlite").path
        do {
            let store = ItemStore(db: try AsaDatabase(path: path))
            _ = try store.upsert(draft("persist"), at: t0)
        }
        let reopened = ItemStore(db: try AsaDatabase(path: path))
        #expect(try reopened.list(filter: .all, query: nil, limit: 100).count == 1)
    }

    @Test func imagesIncludesPinnedOldestFirst() throws {
        let store = try makeStore()
        let i1 = try store.upsert(draft("i1", kind: .image, hash: "h1"), at: t1).item
        let i0 = try store.upsert(draft("i0", kind: .image, hash: "h0"), at: t0).item
        _ = try store.upsert(draft("text"), at: t2)
        try store.setPinned(i0.id, true)
        #expect(try store.images().map(\.id) == [i0.id, i1.id])
    }
}
