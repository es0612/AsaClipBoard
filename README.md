# AsaClipBoard

テンプレとスクショを大量に作る人が、探しに行かずに、いま要るものを選んで貼れる Mac のクリップボードアプリ。

- 状態: **v0.1 実装中**（v2 の作り直し。旧版は `archive/v1` タグ）
- 対象: macOS 26 以上、直接配布（Mac App Store は使わない）
- 構成: ロジックの `AsaCore`（Swift パッケージ）＋ アプリ本体。保存は GRDB、ホットキーは KeyboardShortcuts
- 売り: テンプレの自動提案（v0.2〜）とスクショ棚（v0.1）

## 開発
```
cd AsaCore && swift test
```

仕様は `.kiro/specs/asaclip-v2/design.md`、計画は `.kiro/specs/asaclip-v2/tasks.md`。
