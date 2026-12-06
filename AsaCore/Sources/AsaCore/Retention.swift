import Foundation

public struct RetentionPolicy: Sendable {
    public var imageMaxAge: TimeInterval = 30 * 86_400
    public var imageMaxTotalBytes: Int = 2_000_000_000

    public init() {}
}

/// 画像の期限・容量の掃除。テキストは消さない。ピンは期限でも容量でも消さない（容量の合計には数える）
public struct RetentionSweeper: Sendable {
    private let store: ItemStore
    private let blobs: BlobStore

    public init(store: ItemStore, blobs: BlobStore) {
        self.store = store
        self.blobs = blobs
    }

    /// 消した項目の id を返す
    public func sweep(now: Date, policy: RetentionPolicy) throws -> [UUID] {
        var deleted: [UUID] = []

        // ① 期限切れ（lastCopiedAt + imageMaxAge <= now）のピン無し画像
        var remaining: [ClipItem] = []
        for image in try store.images() {
            if !image.pinned, image.lastCopiedAt.addingTimeInterval(policy.imageMaxAge) <= now {
                try remove(image)
                deleted.append(image.id)
            } else {
                remaining.append(image)
            }
        }

        // ② 容量超過なら、ピン無しを lastCopiedAt の古い順（images() の並び）に消す
        var total = remaining.reduce(0) { $0 + $1.byteSize }
        for image in remaining where !image.pinned {
            if total <= policy.imageMaxTotalBytes { break }
            try remove(image)
            deleted.append(image.id)
            total -= image.byteSize
        }
        return deleted
    }

    private func remove(_ image: ClipItem) throws {
        guard let row = try store.delete(image.id) else { return }
        blobs.remove(paths: [row.payloadPath] + (row.thumbPath.map { [$0] } ?? []))
    }
}
