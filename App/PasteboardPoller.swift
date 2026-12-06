import AppKit
import AsaCore

/// 0.5 秒ごとに changeCount を見て、変わったら（除外でなければ）snapshot を渡す。
@MainActor
final class PasteboardPoller {
    private let pasteboard: NSPasteboard
    private let interval: TimeInterval
    private let onChange: (PasteboardSnapshot, String?) -> Void
    private var timer: Timer?
    private var lastChangeCount: Int

    init(pasteboard: NSPasteboard = .general, interval: TimeInterval = 0.5,
         onChange: @escaping (PasteboardSnapshot, String?) -> Void) {
        self.pasteboard = pasteboard
        self.interval = interval
        self.onChange = onChange
        lastChangeCount = pasteboard.changeCount
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        // 型だけで先に除外を判定し、除外するもののデータは読まない
        if Classifier.precheck(types: PasteboardBridge.types(of: pasteboard)) != nil { return }
        let snapshot = PasteboardBridge.snapshot(of: pasteboard)
        let source = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        onChange(snapshot, source)
    }
}
