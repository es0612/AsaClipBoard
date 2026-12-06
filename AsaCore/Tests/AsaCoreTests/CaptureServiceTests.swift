import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import AsaCore

struct CaptureServiceTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    struct Env {
        let service: CaptureService
        let store: ItemStore
        let blobs: BlobStore
        let log: UsageLog
        let root: URL
    }

    func makeEnv() throws -> Env {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let db = try AsaDatabase.inMemory()
        let store = ItemStore(db: db), log = UsageLog(db: db), blobs = BlobStore(root: root)
        let t = t0
        let service = CaptureService(store: store, blobs: blobs, log: log, clock: { t })
        return Env(service: service, store: store, blobs: blobs, log: log, root: root)
    }

    func text(_ s: String) -> PasteboardSnapshot {
        PasteboardSnapshot(items: [[PasteboardTypes.plainText: Data(s.utf8)]])
    }

    func makePNG() throws -> Data {
        let ctx = try #require(CGContext(
            data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    func copyCount(_ e: Env) throws -> Int {
        try e.log.count(kind: .copy, origin: nil, itemKind: nil,
                        from: .distantPast, to: .distantFuture)
    }

    @Test func storesNewTextAndLogsCopy() throws {
        let e = try makeEnv()
        let r = e.service.ingest(text("こんにちは"), sourceApp: "com.tinyspeck.slackmacgap")
        guard case let .stored(id, isNew) = r else { Issue.record("not stored: \(r)"); return }
        #expect(isNew)
        let events = try e.log.events(itemID: id)
        #expect(events.count == 1)
        #expect(events[0].kind == .copy)
        #expect(events[0].itemKind == .text)
        #expect(events[0].appBundleID == "com.tinyspeck.slackmacgap")
        #expect(events[0].at == t0)
        let item = try #require(try e.store.item(id))
        #expect(item.plainText == "こんにちは")
        #expect(item.byteSize > 0)
    }

    @Test func secondCopyOfSameTextLogsAgain() throws {
        let e = try makeEnv()
        let snap = text("again")
        guard case let .stored(id1, new1) = e.service.ingest(snap, sourceApp: nil),
              case let .stored(id2, new2) = e.service.ingest(snap, sourceApp: nil)
        else { Issue.record("not stored"); return }
        #expect(new1 && !new2)
        #expect(id1 == id2)
        #expect(try e.log.events(itemID: id1).count == 2)
        #expect(try e.store.list(filter: .all, query: nil, limit: 100).count == 1)
        let files = try FileManager.default.contentsOfDirectory(atPath: e.root.appendingPathComponent("blobs").path)
        #expect(files.count == 1)
    }

    @Test func ownWriteIsNotCountedAsCopy() throws {
        let e = try makeEnv()
        let snap = PasteboardSnapshot(items: [[
            PasteboardTypes.plainText: Data("x".utf8), PasteboardTypes.ownWrite: Data(),
        ]])
        #expect(e.service.ingest(snap, sourceApp: "a") == .skipped(.ownWrite))
        #expect(try copyCount(e) == 0)
        #expect(try e.store.list(filter: .all, query: nil, limit: 100).isEmpty)
    }

    @Test func storesImageWithThumbnail() throws {
        let e = try makeEnv()
        let snap = PasteboardSnapshot(items: [[PasteboardTypes.png: try makePNG()]])
        guard case let .stored(id, isNew) = e.service.ingest(snap, sourceApp: nil) else {
            Issue.record("not stored"); return
        }
        #expect(isNew)
        let item = try #require(try e.store.item(id))
        #expect(item.kind == .image)
        #expect(item.plainText == nil)
        let thumb = try #require(item.thumbPath)
        #expect(FileManager.default.fileExists(atPath: e.blobs.url(for: thumb).path))
        #expect(try e.log.events(itemID: id)[0].itemKind == .image)
    }

    @Test func storageFailureDoesNotThrow() throws {
        let e = try makeEnv()
        let blobsDir = e.root.appendingPathComponent("blobs")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: blobsDir.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: blobsDir.path) }
        #expect(e.service.ingest(text("fail"), sourceApp: nil) == .skipped(.storageFailed))
        #expect(try e.store.list(filter: .all, query: nil, limit: 100).isEmpty)
        #expect(try copyCount(e) == 0)
    }

    @Test func tooLargeIsSkipped() throws {
        let e = try makeEnv()
        let big = PasteboardSnapshot(items: [[PasteboardTypes.png: Data(count: 50_000_001)]])
        #expect(e.service.ingest(big, sourceApp: nil) == .skipped(.tooLarge))
        #expect(try e.store.list(filter: .all, query: nil, limit: 100).isEmpty)
        #expect(try copyCount(e) == 0)
    }

    @Test func preservesRichFormatsInPayload() throws {
        let e = try makeEnv()
        let snap = PasteboardSnapshot(items: [[
            PasteboardTypes.plainText: Data("rich".utf8),
            PasteboardTypes.rtf: Data("{\\rtf1 rich}".utf8),
            PasteboardTypes.html: Data("<b>rich</b>".utf8),
        ]])
        guard case let .stored(id, _) = e.service.ingest(snap, sourceApp: nil) else {
            Issue.record("not stored"); return
        }
        let item = try #require(try e.store.item(id))
        let payload = try e.blobs.readPayload(path: item.payloadPath)
        #expect(payload.contains(type: PasteboardTypes.plainText))
        #expect(payload.contains(type: PasteboardTypes.rtf))
        #expect(payload.contains(type: PasteboardTypes.html))
    }
}
