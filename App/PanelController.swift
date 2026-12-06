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

    func toggle() { isOpen ? close() : open() }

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

    /// true を返したキーは検索欄に渡さない
    private func handle(_ event: NSEvent) -> Bool {
        let cmd = event.modifierFlags.contains(.command)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        switch event.keyCode {
        case 53: // Esc
            if model.previewing != nil { model.previewing = nil } else { close() }
            return true
        case 126: model.move(.up); return true
        case 125: model.move(.down); return true
        case 123 where model.tab == .image: model.move(.left); return true
        case 124 where model.tab == .image: model.move(.right); return true
        case 36, 76: model.pickSelected(); return true
        case 48: model.cycleTab(); return true
        case 49 where model.query.isEmpty && !cmd: model.togglePreview(); return true
        case 51 where cmd: model.deleteSelected(); return true
        default: break
        }
        guard cmd else { return false }
        if chars == "p" { model.togglePin(); return true }
        if chars == "y" { model.togglePreview(); return true }
        if let n = Int(chars), (1...9).contains(n) { model.pick(number: n); return true }
        return false
    }
}
