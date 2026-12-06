/// パネルのキー操作の割り当て。AppKit に触らずテストできるよう、キーコードと状態だけで決める。
public enum PanelKeyAction: Sendable, Equatable {
    case close, closePreview, pick, cycleTab, togglePreview, delete, togglePin
    case move(MoveDirection)
    case pickNumber(Int)
}

public struct PanelKeyContext: Sendable {
    public var hasMarkedText: Bool   // 日本語入力などの変換中か
    public var isImageTab: Bool
    public var queryEmpty: Bool
    public var previewing: Bool

    public init(hasMarkedText: Bool, isImageTab: Bool, queryEmpty: Bool, previewing: Bool) {
        self.hasMarkedText = hasMarkedText
        self.isImageTab = isImageTab
        self.queryEmpty = queryEmpty
        self.previewing = previewing
    }
}

public enum PanelKeyRouter {
    /// nil は「パネルでは扱わず、検索欄（入力メソッド）に渡す」
    public static func action(keyCode: UInt16, command: Bool, characters: String,
                              context c: PanelKeyContext) -> PanelKeyAction? {
        // 変換中のキーは確定・候補選択・取り消しに使われるので、一切横取りしない
        if c.hasMarkedText { return nil }
        switch keyCode {
        case 53: return c.previewing ? .closePreview : .close
        case 126: return .move(.up)
        case 125: return .move(.down)
        case 123: return c.isImageTab ? .move(.left) : nil
        case 124: return c.isImageTab ? .move(.right) : nil
        case 36, 76: return .pick
        case 48: return .cycleTab
        case 49 where c.queryEmpty && !command: return .togglePreview
        case 51 where command: return .delete
        default: break
        }
        guard command else { return nil }
        let ch = characters.lowercased()
        if ch == "p" { return .togglePin }
        if ch == "y" { return .togglePreview }
        if let n = Int(ch), (1...9).contains(n) { return .pickNumber(n) }
        return nil
    }
}
