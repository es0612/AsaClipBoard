import Foundation
import Testing
@testable import AsaCore

struct RetentionTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let day: TimeInterval = 86_400
    let policy = RetentionPolicy()

    struct Env {
        let root: URL
        let store: ItemStore
        let blobs: BlobStore
        let sweeper: RetentionSweeper
    }

    func makeEnv() throws -> Env {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("retention-\(UUID().uuidString)")
        let db = try AsaDatabase.inMemory()
        let store = ItemStore(db: db)
        let blobs = BlobStore(root: root)
        return Env(root: root, store: store, blobs: blobs, sweeper: RetentionSweeper(store: store, blobs: blobs))
    }

    /// ファイルも実際に作る
    @discardableResult
    func addImage(_ env: Env, bytes: Int = 10, at: Date, pinned: Bool = false) throws -> ClipItem {
        let id = UUID()
        let payload = "blobs/\(id.uuidString).plist"
        let thumb = "thumbs/\(id.uuidString).png"
        try Data([1]).write(to: env.blobs.url(for: payload))
        try Data([2]).write(to: env.blobs.url(for: thumb))
        let item = try env.store.upsert(
            ItemDraft(
                kind: .image, plainText: nil, contentHash: "img-\(id)", payloadPath: payload,
                thumbPath: thumb, byteSize: bytes, sourceAppBundleID: nil),
            at: at).item
        if pinned { try env.store.setPinned(item.id, true) }
        return item
    }

    func exists(_ env: Env, _ path: String?) -> Bool {
        FileManager.default.fileExists(atPath: env.blobs.url(for: path!).path)
    }

    @Test func keepsImageBeforeExpiry() throws {
        let env = try makeEnv()
        let img = try addImage(env, at: t0)
        let deleted = try env.sweeper.sweep(now: t0.addingTimeInterval(30 * day - 1), policy: policy)
        #expect(deleted.isEmpty)
        #expect(try env.store.item(img.id) != nil)
    }

    @Test func deletesImageAtExpiry() throws {
        let env = try makeEnv()
        let img = try addImage(env, at: t0)
        let deleted = try env.sweeper.sweep(now: t0.addingTimeInterval(30 * day), policy: policy)
        #expect(deleted == [img.id])
        #expect(try env.store.item(img.id) == nil)
        #expect(!exists(env, img.payloadPath))
        #expect(!exists(env, img.thumbPath))
    }

    @Test func secondSweepIsNoop() throws {
        let env = try makeEnv()
        try addImage(env, at: t0)
        let now = t0.addingTimeInterval(31 * day)
        #expect(try env.sweeper.sweep(now: now, policy: policy).count == 1)
        #expect(try env.sweeper.sweep(now: now, policy: policy).isEmpty)
    }

    @Test func recentlyUsedImageIsKept() throws {
        let env = try makeEnv()
        let img = try addImage(env, at: t0)
        try env.store.markUsed(img.id, at: t0.addingTimeInterval(20 * day))
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(30 * day), policy: policy).isEmpty)
        #expect(try env.store.item(img.id) != nil)
        // 最後の使用（t0+20日）から 30 日の直前・ちょうど
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(50 * day - 1), policy: policy).isEmpty)
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(50 * day), policy: policy) == [img.id])
        #expect(try env.store.item(img.id) == nil)
    }

    @Test func pinnedImageNeverExpires() throws {
        let env = try makeEnv()
        let img = try addImage(env, at: t0, pinned: true)
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(365 * day), policy: policy).isEmpty)
        #expect(try env.store.item(img.id) != nil)
        #expect(exists(env, img.payloadPath))
    }

    @Test func neverDeletesText() throws {
        let env = try makeEnv()
        let item = try env.store.upsert(
            ItemDraft(
                kind: .text, plainText: "t", contentHash: "th", payloadPath: "blobs/t.plist",
                thumbPath: nil, byteSize: 1, sourceAppBundleID: nil),
            at: t0).item
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(365 * day), policy: policy).isEmpty)
        #expect(try env.store.item(item.id) != nil)
    }

    @Test func capDeletesOldestUnpinnedFirst() throws {
        let env = try makeEnv()
        let a = try addImage(env, bytes: 60, at: t0)
        let b = try addImage(env, bytes: 60, at: t0.addingTimeInterval(60))
        var p = policy
        p.imageMaxTotalBytes = 100
        let deleted = try env.sweeper.sweep(now: t0.addingTimeInterval(120), policy: p)
        #expect(deleted == [a.id])
        #expect(try env.store.item(b.id) != nil)
        #expect(!exists(env, a.payloadPath))
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(120), policy: p).isEmpty)
    }

    @Test func capIgnoresPinnedEvenIfOver() throws {
        let env = try makeEnv()
        let img = try addImage(env, bytes: 150, at: t0, pinned: true)
        var p = policy
        p.imageMaxTotalBytes = 100
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(60), policy: p).isEmpty)
        #expect(try env.store.item(img.id) != nil)
    }

    @Test func pinnedBytesCountTowardCap() throws {
        let env = try makeEnv()
        try addImage(env, bytes: 80, at: t0, pinned: true)
        let b = try addImage(env, bytes: 30, at: t0.addingTimeInterval(60))
        var p = policy
        p.imageMaxTotalBytes = 100
        #expect(try env.sweeper.sweep(now: t0.addingTimeInterval(120), policy: p) == [b.id])
    }
}
