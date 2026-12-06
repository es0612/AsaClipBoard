import AppKit
import AsaCore
import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    /// 2026-12-06 オーナーが ⌃⌘V を選択（⌘⇧V は書式なし貼り付けと重なるため）
    static let openPanel = Self("openPanel", default: .init(.v, modifiers: [.control, .command]))
}

/// キー入力を検索欄より先に受け取れるパネル（矢印・Enter・ショートカットを横取りする）
final class KeyPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyHandler?(event) == true { return }
        super.sendEvent(event)
    }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let env: AppEnvironment
    private let model: PanelModel
    private var panel: KeyPanel?
    private(set) var previousApp: NSRunningApplication?

    init(env: AppEnvironment, onPick: @escaping (ClipItem, PasteOrigin) -> Void) {
        self.env = env
        model = PanelModel(env: env)
        super.init()
        model.onPick = onPick
    }

    var isOpen: Bool { panel?.isVisible == true }

    func toggle() { isOpen ? dismiss() : open() }

    func open() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier != Bundle.main.bundleIdentifier { previousApp = front }
        try? env.log.record(UsageEvent(id: UUID(), kind: .panelOpen, itemID: nil, itemKind: nil,
                                       appBundleID: previousApp?.bundleIdentifier, at: Date(),
                                       origin: nil, suggestionRank: nil, suggestedTop3: []))
        model.resetForOpen()
        let panel = self.panel ?? makePanel()
        self.panel = panel
        center(panel)
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.orderOut(nil)
        model.previewing = nil
    }

    /// 貼らずに閉じる（Esc・もう一度ホットキー）: 開く前のアプリに入力を戻す
    func dismiss() {
        close()
        previousApp?.activate()
    }

    /// デバッグ用: パネルの中身を PNG に書き出す（画面収録の権限は使わない）
    func renderSnapshot(to url: URL, tab: PanelTab) {
        model.tab = tab
        guard let view = panel?.contentView else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    private func makePanel() -> KeyPanel {
        let panel = KeyPanel(contentRect: NSRect(origin: .zero, size: PanelLayout.size),
                             styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PanelView(model: model))
        panel.delegate = self
        panel.keyHandler = { [weak self] event in self?.handle(event) ?? false }
        return panel
    }

    private func center(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: frame.midX - PanelLayout.size.width / 2,
                                     y: frame.midY - PanelLayout.size.height / 2))
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        MainActor.assumeIsolated { close() }
    }

    /// true を返したキーは検索欄に渡さない。判定は AsaCore の PanelKeyRouter（変換中は横取りしない）
    private func handle(_ event: NSEvent) -> Bool {
        let composing = (panel?.firstResponder as? NSTextView)?.hasMarkedText() ?? false
        let context = PanelKeyContext(hasMarkedText: composing, isImageTab: model.tab == .image,
                                      queryEmpty: model.query.isEmpty, previewing: model.previewing != nil)
        guard let action = PanelKeyRouter.action(keyCode: event.keyCode,
                                                 command: event.modifierFlags.contains(.command),
                                                 characters: event.charactersIgnoringModifiers ?? "",
                                                 context: context) else { return false }
        switch action {
        case .close: dismiss()
        case .closePreview: model.previewing = nil
        case .move(let d): model.move(d)
        case .pick: model.pickSelected()
        case .cycleTab: model.cycleTab()
        case .togglePreview: model.togglePreview()
        case .delete: model.deleteSelected()
        case .togglePin: model.togglePin()
        case .pickNumber(let n): model.pick(number: n)
        }
        return true
    }
}
