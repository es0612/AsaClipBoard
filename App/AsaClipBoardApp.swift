import AsaCore
import SwiftUI

@main
struct AsaClipBoardApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Settings {
            SettingsView(model: model)
        }
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(systemName: model.pasteboardAccessDenied || model.startupError != nil
                  ? "exclamationmark.triangle" : "doc.on.clipboard")
        }
    }
}

private struct MenuContent: View {
    let model: AppModel

    var body: some View {
        if let error = model.startupError {
            Text(error)
            Divider()
        }
        if model.pasteboardAccessDenied {
            Text("クリップボードの読み取りが拒否されています（システム設定 > プライバシーとセキュリティ）")
            Divider()
        }
        Button("パネルを開く") { model.openPanel() }
        SettingsLink { Text("設定…") }
            .keyboardShortcut(",")
        Divider()
        Button("終了") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
