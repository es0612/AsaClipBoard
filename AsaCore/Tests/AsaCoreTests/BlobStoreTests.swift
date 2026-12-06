import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import AsaCore

struct BlobStoreTests {
    func tempRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func makePNG(width: Int, height: Int) throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    @Test func payloadRoundTrips() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BlobStore(root: root)
        let snapshot = PasteboardSnapshot(items: [["public.utf8-plain-text": Data("こんにちは".utf8)]])
        let (path, bytes) = try store.writePayload(snapshot, id: UUID())
        #expect(bytes > 0)
        #expect(try store.readPayload(path: path) == snapshot)
    }

    @Test func thumbnailIsBoundedTo320() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BlobStore(root: root)
        let path = try store.writeThumbnail(imageData: try makePNG(width: 4000, height: 3000), id: UUID())
        let data = try Data(contentsOf: store.url(for: path))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 320)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 240)
    }

    @Test func removeIgnoresMissingFiles() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BlobStore(root: root)
        let (path, _) = try store.writePayload(PasteboardSnapshot(items: []), id: UUID())
        store.remove(paths: [path, "blobs/does-not-exist.plist"])
        #expect(!FileManager.default.fileExists(atPath: store.url(for: path).path))
    }
}
