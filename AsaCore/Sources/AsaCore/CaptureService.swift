import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum CaptureResult: Sendable, Equatable {
    case stored(UUID, isNew: Bool)
    case skipped(SkipReason)
}

/// クリップボードの内容を判定し、保存して「コピーした」出来事を記録する
public final class CaptureService: Sendable {
    /// 1 回のコピーの合計がこれを超えたら保存しない（ちょうどは保存する）
    static let maxTotalBytes = 50_000_000

    private let store: ItemStore
    private let blobs: BlobStore
    private let log: UsageLog
    private let clock: @Sendable () -> Date

    public init(store: ItemStore, blobs: BlobStore, log: UsageLog, clock: @escaping @Sendable () -> Date) {
        self.store = store
        self.blobs = blobs
        self.log = log
        self.clock = clock
    }

    public func ingest(_ s: PasteboardSnapshot, sourceApp: String?) -> CaptureResult {
        let kind: ItemKind
        let plainText: String?
        let hash: String
        let imageData: Data?
        let payloadSnapshot: PasteboardSnapshot
        switch Classifier.classify(s) {
        case .skip(let reason):
            return .skipped(reason)
        case .text(let text):
            kind = .text; plainText = text; hash = ContentHash.of(text: text); imageData = nil
            payloadSnapshot = Self.textOnly(s)
        case .image(let data, let uti):
            guard let png = uti == PasteboardTypes.png ? data : Self.pngData(from: data) else {
                return .skipped(.unsupported)
            }
            kind = .image; plainText = nil; hash = ContentHash.of(data: data); imageData = png
            payloadSnapshot = PasteboardSnapshot(items: [[PasteboardTypes.png: png]])
        }
        // 上限は「保存する形式に絞った後」の大きさで見る（スクショに添えられた巨大な TIFF で捨てないため）
        let total = payloadSnapshot.items.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.count } }
        if total > Self.maxTotalBytes { return .skipped(.tooLarge) }

        let now = clock()
        let item: ClipItem
        let isNew: Bool
        do {
            if let existing = try store.find(hash: hash) {
                // 繰り返しのコピー: ファイルは書かず、先頭に上げるだけ
                let draft = ItemDraft(
                    kind: existing.kind, plainText: existing.plainText, contentHash: existing.contentHash,
                    payloadPath: existing.payloadPath, thumbPath: existing.thumbPath,
                    byteSize: existing.byteSize, sourceAppBundleID: sourceApp)
                (item, isNew) = try store.upsert(draft, at: now)
            } else {
                let id = UUID()
                var written: [String] = []
                do {
                    let payload = try blobs.writePayload(payloadSnapshot, id: id)
                    written.append(payload.path)
                    var thumb: String?
                    if let imageData {
                        thumb = try blobs.writeThumbnail(imageData: imageData, id: id)
                        written.append(thumb!)
                    }
                    let draft = ItemDraft(
                        kind: kind, plainText: plainText, contentHash: hash,
                        payloadPath: payload.path, thumbPath: thumb,
                        byteSize: payload.bytes, sourceAppBundleID: sourceApp)
                    (item, isNew) = try store.upsert(draft, at: now)
                } catch {
                    blobs.remove(paths: written + ["blobs/\(id.uuidString).plist", "thumbs/\(id.uuidString).png"])
                    throw error
                }
            }
        } catch {
            return .skipped(.storageFailed)
        }

        // 保存は済んでいるので、出来事の記録に失敗しても項目は成功として返す
        try? log.record(UsageEvent(
            kind: .copy, itemID: item.id, itemKind: item.kind, appBundleID: sourceApp, at: now))
        return .stored(item.id, isNew: isNew)
    }

    /// テキストの項目は、テキスト系の形式だけを残す（文章に添えられた画像の形式は捨てる）
    static let textTypes: Set<String> = [
        PasteboardTypes.plainText, PasteboardTypes.utf16PlainText, PasteboardTypes.rtf,
        PasteboardTypes.html, PasteboardTypes.url,
    ]

    static func textOnly(_ s: PasteboardSnapshot) -> PasteboardSnapshot {
        PasteboardSnapshot(items: s.items
            .map { $0.filter { textTypes.contains($0.key) } }
            .filter { !$0.isEmpty })
    }

    /// TIFF などを PNG に変換する（画像は PNG で保存し、PNG で貼る: design §6.2）
    static func pngData(from data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}
