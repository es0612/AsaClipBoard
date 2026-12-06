import AppKit
import ApplicationServices
import AsaCore

/// 選んだ項目をクリップボードに戻し、直前のアプリに戻って ⌘V を送る。
/// アクセシビリティ未許可なら貼らずに「⌘V で貼ってください」を出す。
@MainActor
final class Paster {
    private let env: AppEnvironment
    private let toast = Toast()
    private static let promptedKey = "accessibilityPrompted"

    init(env: AppEnvironment) { self.env = env }

    func paste(_ item: ClipItem, origin: PasteOrigin, into app: NSRunningApplication?,
               allowPrompt: Bool = true) {
        guard let snapshot = try? env.blobs.readPayload(path: item.payloadPath) else {
            toast.show("この項目を読み込めませんでした")
            return
        }
        PasteboardBridge.write(snapshot, to: .general, markOwn: true)
        let now = Date()
        try? env.store.markUsed(item.id, at: now)
        try? env.log.record(UsageEvent(id: UUID(), kind: .paste, itemID: item.id, itemKind: item.kind,
                                       appBundleID: app?.bundleIdentifier, at: now, origin: origin,
                                       suggestionRank: nil, suggestedTop3: []))
        app?.activate()

        guard AXIsProcessTrusted() else {
            toast.show("コピーしました。⌘V で貼ってください")
            if allowPrompt, !UserDefaults.standard.bool(forKey: Self.promptedKey) {
                UserDefaults.standard.set(true, forKey: Self.promptedKey)
                let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            }
            return
        }
        // 相手のアプリが前面に戻るのを少し待ってから ⌘V を送る
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { Self.sendCommandV() }
    }

    private static func sendCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}

/// 画面中央に 2 秒だけ出る小さな知らせ
@MainActor
final class Toast {
    private var window: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(_ message: String) {
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = .white
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 40, height: label.frame.height + 24)
        let panel = window ?? NSPanel(contentRect: NSRect(origin: .zero, size: size),
                                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.setContentSize(size)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        let box = NSView(frame: NSRect(origin: .zero, size: size))
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        box.layer?.cornerRadius = 10
        label.frame.origin = NSPoint(x: 20, y: 12)
        box.addSubview(label)
        panel.contentView = box
        if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
        }
        panel.orderFrontRegardless()
        window = panel
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.window?.orderOut(nil) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}
