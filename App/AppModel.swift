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
    @ObservationIgnored private var paster: Paster?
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

        paster = Paster(env: env)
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

    /// パネルで選ばれた項目を、開く直前の手前のアプリに貼る
    func pick(_ item: ClipItem, origin: PasteOrigin) {
        let target = panel?.previousApp
        panel?.close()
        paster?.paste(item, origin: origin, into: target)
    }

    func usageSummary(now: Date = Date(), calendar: Calendar = .current) -> UsageSummary {
        guard let log = env?.log else { return UsageSummary() }
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let weekAgo = calendar.date(byAdding: .day, value: -6, to: today)!
        return UsageSummary(
            panelOpensToday: (try? log.count(kind: .panelOpen, origin: nil, itemKind: nil, from: today, to: tomorrow)) ?? 0,
            imagePastesWeek: (try? log.count(kind: .paste, origin: nil, itemKind: .image, from: weekAgo, to: tomorrow)) ?? 0,
            pastesWeek: (try? log.count(kind: .paste, origin: nil, itemKind: nil, from: weekAgo, to: tomorrow)) ?? 0)
    }

    /// --debug-open-panel: 起動直後にパネルを開く
    /// --debug-render-panel <dir>: パネルを開き、すべて・画像タブを <dir>/panel-all.png, panel-image.png に書き出し、閉じてもう一度開く
    private func runDebugArguments(_ panel: PanelController) {
        let args = CommandLine.arguments
        if args.contains("--debug-open-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { panel.open() }
        }
        // --debug-paste <n>: 起動時の手前のアプリに、すべてタブの n 番目を貼る（アクセシビリティの案内は出さない）
        if let i = args.firstIndex(of: "--debug-paste"), args.indices.contains(i + 1), let n = Int(args[i + 1]),
           let env, let items = try? env.store.list(filter: .all, query: nil, limit: n), items.count >= n {
            let target = NSWorkspace.shared.frontmostApplication
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.paster?.paste(items[n - 1], origin: .history, into: target, allowPrompt: false)
            }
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
