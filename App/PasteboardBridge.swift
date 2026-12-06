import AppKit
import AsaCore

/// NSPasteboard と PasteboardSnapshot の変換。読むのは Classifier.readableTypes の型だけ。
enum PasteboardBridge {
    /// item ごとの型の一覧。データは読まない（秘匿の判定に使う）。
    static func types(of pb: NSPasteboard) -> [[String]] {
        (pb.pasteboardItems ?? []).map { $0.types.map(\.rawValue) }
    }

    static func snapshot(of pb: NSPasteboard) -> PasteboardSnapshot {
        let readable = Set(Classifier.readableTypes)
        let items: [[String: Data]] = (pb.pasteboardItems ?? []).map { item in
            var dict: [String: Data] = [:]
            for type in item.types where readable.contains(type.rawValue) {
                if let data = item.data(forType: type) { dict[type.rawValue] = data }
            }
            return dict
        }
        return PasteboardSnapshot(items: items)
    }

    /// snapshot を書き戻す。markOwn なら各 item に自分の書き込みの目印を付ける（コピー回数に数えないため）。
    static func write(_ s: PasteboardSnapshot, to pb: NSPasteboard, markOwn: Bool) {
        let items: [NSPasteboardItem] = s.items.map { dict in
            let item = NSPasteboardItem()
            for (type, data) in dict { item.setData(data, forType: NSPasteboard.PasteboardType(type)) }
            if markOwn { item.setData(Data(), forType: NSPasteboard.PasteboardType(PasteboardTypes.ownWrite)) }
            return item
        }
        pb.clearContents()
        pb.writeObjects(items)
    }
}
