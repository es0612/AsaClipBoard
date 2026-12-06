import AppKit
import AsaCore
import KeyboardShortcuts
import Observation

/// 起動時の配線と、メニューバーに出す状態。
@MainActor
@Observable
final class AppModel {
    private(set) var env: AppEnvironment?
    private(set) var startupError: String?
    private(set) var pasteboardAccessDenied = false

    @ObservationIgnored private var poller: PasteboardPoller?
    @ObservationIgnored private(set) var panel: PanelController?
    @ObservationIgnored private var sweepTimer: Timer?
    /// 取り込みと掃除は 1 本の直列キューで順番に行う（メインスレッドを止めない）
    @ObservationIgnored private let workQueue = DispatchQueue(label: "com.asaclipboard.work", qos: .utility)

    init() {
        do {
            let env = try AppEnvironment.live()
            self.env = env
            start(env)
        } catch {
            startupError = "保存先を開けませんでした: \(error.localizedDescription)"
        }
    }

    private func start(_ env: AppEnvironment) {
        pasteboardAccessDenied = NSPasteboard.general.accessBehavior == .alwaysDeny

        let capture = env.capture
        let queue = workQueue
        let poller = PasteboardPoller { snapshot, source in
            queue.async { _ = capture.ingest(snapshot, sourceApp: source) }
        }
        poller.start()
        self.poller = poller

        let panel = PanelController(env: env) { [weak self] item, origin in self?.pick(item, origin: origin) }
        self.panel = panel
        KeyboardShortcuts.onKeyUp(for: .openPanel) { [weak self] in self?.panel?.toggle() }
        runDebugArguments(panel)

        sweep()
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sweep() }
        }
        RunLoop.main.add(timer, forMode: .common)
        sweepTimer = timer
    }

    func openPanel() { panel?.open() }

    /// パネルで選ばれた項目を貼る（Task 8 で Paster につなぐ）
    func pick(_ item: ClipItem, origin: PasteOrigin) {
        panel?.close()
    }

    /// --debug-open-panel: 起動直後にパネルを開く
    /// --debug-render-panel <dir>: パネルを開き、すべて・画像タブを <dir>/panel-all.png, panel-image.png に書き出し、閉じてもう一度開く
    private func runDebugArguments(_ panel: PanelController) {
        let args = CommandLine.arguments
        if args.contains("--debug-open-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { panel.open() }
        }
        if let i = args.firstIndex(of: "--debug-render-panel"), args.indices.contains(i + 1) {
            let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                panel.open()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    panel.renderSnapshot(to: dir.appendingPathComponent("panel-all.png"), tab: .all)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        panel.renderSnapshot(to: dir.appendingPathComponent("panel-image.png"), tab: .image)
                        // 2 周目: 閉じてもう一度開く（開いた記録が 2 件目として残るかの確認用）
                        panel.close()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { panel.open() }
                    }
                }
            }
        }
    }

    private func sweep() {
        guard let env else { return }
        let sweeper = env.sweeper
        let policy = env.retentionPolicy
        workQueue.async { _ = try? sweeper.sweep(now: Date(), policy: policy) }
    }
}
