import Foundation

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
        let total = s.items.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.count } }
        if total > Self.maxTotalBytes { return .skipped(.tooLarge) }

        let kind: ItemKind
        let plainText: String?
        let hash: String
        let imageData: Data?
        switch Classifier.classify(s) {
        case .skip(let reason):
            return .skipped(reason)
        case .text(let text):
            kind = .text; plainText = text; hash = ContentHash.of(text: text); imageData = nil
        case .image(let data, _):
            kind = .image; plainText = nil; hash = ContentHash.of(data: data); imageData = data
        }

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
                    let payload = try blobs.writePayload(s, id: id)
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
}
