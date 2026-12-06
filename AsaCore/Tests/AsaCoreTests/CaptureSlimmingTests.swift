import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import AsaCore

/// 最終レビューの指摘 3・4: 画像に添えられた別形式や、文章に添えられた画像で、容量超過や棚の混入が起きないこと
struct CaptureSlimmingTests {
    let base = CaptureServiceTests()

    func makeTIFF() throws -> Data {
        let png = try base.makePNG()
        let src = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    func payload(_ e: CaptureServiceTests.Env, _ result: CaptureResult) throws -> PasteboardSnapshot {
        guard case let .stored(id, _) = result else { Issue.record("not stored: \(result)"); throw CancellationError() }
        let item = try #require(try e.store.item(id))
        return try e.blobs.readPayload(path: item.payloadPath)
    }

    @Test func screenshotWithHugeTiffKeepsOnlyPng() throws {
        let e = try base.makeEnv()
        let png = try base.makePNG()
        let snap = PasteboardSnapshot(items: [[PasteboardTypes.png: png, PasteboardTypes.tiff: Data(count: 59_000_000)]])
        let p = try payload(e, e.service.ingest(snap, sourceApp: nil))
        #expect(p.contains(type: PasteboardTypes.png))
        #expect(!p.contains(type: PasteboardTypes.tiff))
    }

    @Test func tiffOnlyImageIsStoredAsPng() throws {
        let e = try base.makeEnv()
        let snap = PasteboardSnapshot(items: [[PasteboardTypes.tiff: try makeTIFF()]])
        let p = try payload(e, e.service.ingest(snap, sourceApp: nil))
        #expect(p.contains(type: PasteboardTypes.png))
        #expect(!p.contains(type: PasteboardTypes.tiff))
    }

    @Test func textWithHugeAttachedImageKeepsTextFormatsOnly() throws {
        let e = try base.makeEnv()
        let snap = PasteboardSnapshot(items: [[
            PasteboardTypes.plainText: Data("議事録です".utf8),
            PasteboardTypes.rtf: Data("{\\rtf1 x}".utf8),
            PasteboardTypes.tiff: Data(count: 60_000_000),
        ]])
        let p = try payload(e, e.service.ingest(snap, sourceApp: nil))
        #expect(p.contains(type: PasteboardTypes.plainText))
        #expect(p.contains(type: PasteboardTypes.rtf))
        #expect(!p.contains(type: PasteboardTypes.tiff))
    }

    @Test func slimmedPayloadStillOverCapIsSkipped() throws {
        let e = try base.makeEnv()
        let snap = PasteboardSnapshot(items: [[PasteboardTypes.plainText: Data(String(repeating: "a", count: 50_000_001).utf8)]])
        #expect(e.service.ingest(snap, sourceApp: nil) == .skipped(.tooLarge))
    }
}
