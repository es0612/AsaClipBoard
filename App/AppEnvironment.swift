import AsaCore
import Foundation

/// アプリ全体で 1 つだけ持つ依存の束。データは ~/Library/Application Support/AsaClipBoard/ に置く。
@MainActor
final class AppEnvironment {
    let root: URL
    let store: ItemStore
    let blobs: BlobStore
    let log: UsageLog
    let capture: CaptureService
    let sweeper: RetentionSweeper

    init(root: URL, db: AsaDatabase) {
        self.root = root
        store = ItemStore(db: db)
        blobs = BlobStore(root: root)
        log = UsageLog(db: db)
        capture = CaptureService(store: store, blobs: blobs, log: log, clock: { Date() })
        sweeper = RetentionSweeper(store: store, blobs: blobs)
    }

    static func live() throws -> AppEnvironment {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let root = support.appendingPathComponent("AsaClipBoard", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let db = try AsaDatabase(path: root.appendingPathComponent("asa.sqlite").path)
        return AppEnvironment(root: root, db: db)
    }

    /// 設定の「画像の保存日数」を反映した掃除のルール。
    var retentionPolicy: RetentionPolicy {
        var policy = RetentionPolicy()
        let days = UserDefaults.standard.integer(forKey: "imageRetentionDays")
        if days > 0 { policy.imageMaxAge = TimeInterval(days) * 86_400 }
        return policy
    }
}
