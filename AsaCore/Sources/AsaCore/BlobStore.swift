import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum BlobStoreError: Error {
    case invalidImage
    case thumbnailFailed
}

/// ファイル本体の保存先。DB には root からの相対パス（blobs/…、thumbs/…）を持たせる
public final class BlobStore: Sendable {
    private static let thumbnailMaxPixel = 320
    private let root: URL

    public init(root: URL) {
        self.root = root
        let fm = FileManager.default
        try? fm.createDirectory(at: root.appendingPathComponent("blobs"), withIntermediateDirectories: true)
        try? fm.createDirectory(at: root.appendingPathComponent("thumbs"), withIntermediateDirectories: true)
    }

    /// 相対パスの実体
    public func url(for path: String) -> URL {
        root.appendingPathComponent(path)
    }

    public func writePayload(_ s: PasteboardSnapshot, id: UUID) throws -> (path: String, bytes: Int) {
        let data = try s.encoded()
        let path = "blobs/\(id.uuidString).plist"
        try data.write(to: url(for: path), options: .atomic)
        return (path, data.count)
    }

    public func readPayload(path: String) throws -> PasteboardSnapshot {
        try PasteboardSnapshot.decoded(from: Data(contentsOf: url(for: path)))
    }

    /// 長辺 320px の PNG を書いて相対パスを返す
    public func writeThumbnail(imageData: Data, id: UUID) throws -> String {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
            throw BlobStoreError.invalidImage
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.thumbnailMaxPixel,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw BlobStoreError.thumbnailFailed
        }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else {
            throw BlobStoreError.thumbnailFailed
        }
        CGImageDestinationAddImage(dest, thumb, nil)
        guard CGImageDestinationFinalize(dest) else { throw BlobStoreError.thumbnailFailed }
        let path = "thumbs/\(id.uuidString).png"
        try (out as Data).write(to: url(for: path), options: .atomic)
        return path
    }

    /// 無いファイルは無視する
    public func remove(paths: [String]) {
        for path in paths {
            try? FileManager.default.removeItem(at: url(for: path))
        }
    }
}
