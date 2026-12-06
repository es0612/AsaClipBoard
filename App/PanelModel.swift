import AppKit
import AsaCore
import Observation

enum PanelTab: String, CaseIterable, Identifiable {
    case all = "すべて", text = "文字", image = "画像"
    var id: String { rawValue }
    var filter: ItemFilter {
        switch self {
        case .all: .all
        case .text: .text
        case .image: .image
        }
    }
    var columns: Int { self == .image ? PanelLayout.shelfColumns : 1 }
}

enum PanelLayout {
    static let size = NSSize(width: 760, height: 600)   // 2026-12-06 オーナーが「大」を選択
    static let shelfColumns = 3                         // 2026-12-06 オーナーが「3 列」を選択
    static let listLimit = 200
}

/// パネルの表示状態と操作。データの読み書きは AsaCore に任せる。
@MainActor
@Observable
final class PanelModel {
    private(set) var items: [ClipItem] = []
    var tab: PanelTab = .all { didSet { if !batching { reload() } } }
    var query: String = "" { didSet { if !batching { reload() } } }
    @ObservationIgnored private var batching = false
    private(set) var state = PanelState(count: 0, columns: 1)
    var previewing: ClipItem?

    @ObservationIgnored let env: AppEnvironment
    @ObservationIgnored private var thumbCache: [String: NSImage] = [:]
    @ObservationIgnored private var appCache: [String: (name: String, icon: NSImage)] = [:]
    @ObservationIgnored var onPick: (ClipItem, PasteOrigin) -> Void = { _, _ in }

    init(env: AppEnvironment) { self.env = env }

    var selectedItem: ClipItem? { items.indices.contains(state.selected) ? items[state.selected] : nil }

    func reload() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        items = (try? env.store.list(filter: tab.filter, query: q.isEmpty ? nil : q, limit: PanelLayout.listLimit)) ?? []
        state = PanelState(count: items.count, columns: tab.columns, selected: 0)
    }

    /// 開くたびの初期化。読み込みは 1 回だけにする
    func resetForOpen() {
        batching = true
        query = ""
        tab = .all
        batching = false
        previewing = nil
        reload()
    }

    func move(_ d: MoveDirection) { state = state.moved(d) }
    func select(_ index: Int) { if items.indices.contains(index) { state.selected = index } }

    func cycleTab() {
        let all = PanelTab.allCases
        tab = all[(all.firstIndex(of: tab)! + 1) % all.count]
    }

    func origin(of item: ClipItem) -> PasteOrigin {
        if item.pinned { return .pin }
        return tab == .image ? .shelf : .history
    }

    func pickSelected() { if let item = selectedItem { onPick(item, origin(of: item)) } }

    func pick(number n: Int) {
        guard items.indices.contains(n - 1) else { return }
        let item = items[n - 1]
        onPick(item, origin(of: item))
    }

    func togglePin() {
        guard let item = selectedItem else { return }
        try? env.store.setPinned(item.id, !item.pinned)
        let keep = state.selected
        reload()
        select(min(keep, items.count - 1))
    }

    func deleteSelected() {
        guard let item = selectedItem else { return }
        if let removed = try? env.store.delete(item.id) {
            env.blobs.remove(paths: [removed.payloadPath] + (removed.thumbPath.map { [$0] } ?? []))
            thumbCache[removed.thumbPath ?? ""] = nil
        }
        let keep = state.selected
        reload()
        select(min(keep, items.count - 1))
    }

    func togglePreview() { previewing = previewing == nil ? selectedItem : nil }

    func thumbnail(for item: ClipItem) -> NSImage? {
        guard let path = item.thumbPath else { return nil }
        if let cached = thumbCache[path] { return cached }
        let image = NSImage(contentsOf: env.blobs.url(for: path))
        thumbCache[path] = image
        return image
    }

    /// プレビュー用の原寸画像（payload から PNG/TIFF を取り出す）
    func fullImage(for item: ClipItem) -> NSImage? {
        guard let snapshot = try? env.blobs.readPayload(path: item.payloadPath) else { return nil }
        for dict in snapshot.items {
            if let data = dict[PasteboardTypes.png] ?? dict[PasteboardTypes.tiff], let image = NSImage(data: data) {
                return image
            }
        }
        return nil
    }

    func sourceApp(_ bundleID: String?) -> (name: String, icon: NSImage)? {
        guard let bundleID else { return nil }
        if let cached = appCache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        let value = (name, NSWorkspace.shared.icon(forFile: url.path))
        appCache[bundleID] = value
        return value
    }
}
