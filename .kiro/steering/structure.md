# 構成

## ディレクトリ
```
AsaClipBoard/
├── AsaCore/                 # ロジックだけのローカル SPM パッケージ（UI・AppKit を持たない）
│   ├── Package.swift        # 依存: GRDB
│   ├── Sources/AsaCore/     # Model・Store・Retention・UsageLog など
│   └── Tests/AsaCoreTests/  # Swift Testing
├── App/                     # アプリ本体ターゲット（Task 6 で作成予定）
│                            # ClipboardWatcher・Paster・Panel UI・Hotkey
├── project.yml              # XcodeGen（Task 6 で v2 用に書き直し）
├── .kiro/                   # steering と specs（asaclip-v2/ が現行の仕様）
└── .github/workflows/ci.yml
```

## 責務の分け方
| 置き場所 | 持つもの |
|---|---|
| `AsaCore` | 項目・ピン・使用ログの保存、保存期間（Retention）、提案のスコア計算。`swift test` で速く検証できるようにする |
| `App` | `NSPasteboard` の監視、貼り付け（⌘V 送信）、`NSPanel` と SwiftUI、ホットキー |

## 規約
- AppKit に依存するものは `App` に置き、`AsaCore` には入れない
- 時間に依存する処理は時計を注入してテストする
- 旧 v1（約 1.3 万行）は `git checkout archive/v1` で参照できる。流用はしない
- SwiftLint 対象は `App/` と `AsaCore/Sources/`
