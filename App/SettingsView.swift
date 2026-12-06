import AsaCore
import KeyboardShortcuts
import SwiftUI

struct SettingsView: View {
    let model: AppModel
    @AppStorage("imageRetentionDays") private var retentionDays = 30
    @State private var usage = UsageSummary()

    var body: some View {
        Form {
            Section("ショートカット") {
                KeyboardShortcuts.Recorder("パネルを開く", name: .openPanel)
            }
            Section("保存") {
                Picker("画像の保存日数（最後に使ってから）", selection: $retentionDays) {
                    ForEach([7, 30, 90, 365], id: \.self) { Text("\($0) 日").tag($0) }
                }
                Text("ピン留めした画像とテキストは消えません").font(.caption).foregroundStyle(.secondary)
            }
            Section("使用状況") {
                LabeledContent("今日パネルを開いた回数", value: "\(usage.panelOpensToday) 回")
                LabeledContent("過去 7 日に画像を貼った回数", value: "\(usage.imagePastesWeek) 回")
                LabeledContent("過去 7 日に貼った回数（合計）", value: "\(usage.pastesWeek) 回")
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .onAppear { usage = model.usageSummary() }
    }
}

struct UsageSummary {
    var panelOpensToday = 0
    var imagePastesWeek = 0
    var pastesWeek = 0
}
