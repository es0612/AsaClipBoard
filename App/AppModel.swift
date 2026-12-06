import AppKit
import AsaCore
import Observation

/// 起動時の配線と、メニューバーに出す状態。
@MainActor
@Observable
final class AppModel {
    private(set) var env: AppEnvironment?
    private(set) var startupError: String?
    private(set) var pasteboardAccessDenied = false

    @ObservationIgnored private var poller: PasteboardPoller?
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

        sweep()
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sweep() }
        }
        RunLoop.main.add(timer, forMode: .common)
        sweepTimer = timer
    }

    private func sweep() {
        guard let env else { return }
        let sweeper = env.sweeper
        let policy = env.retentionPolicy
        workQueue.async { _ = try? sweeper.sweep(now: Date(), policy: policy) }
    }
}
