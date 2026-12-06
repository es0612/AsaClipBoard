public enum MoveDirection: Sendable { case up, down, left, right }

/// パネルの選択位置。一覧は columns = 1、棚は 3。端で止まる（回り込まない）
public struct PanelState: Sendable, Equatable {
    public var count: Int
    public var columns: Int
    public var selected: Int

    public init(count: Int, columns: Int, selected: Int = 0) {
        self.count = count
        self.columns = max(columns, 1)
        self.selected = selected
    }

    public func moved(_ d: MoveDirection) -> PanelState {
        var next = self
        guard count > 0 else { next.selected = 0; return next }
        let col = selected % columns
        switch d {
        case .up: if selected - columns >= 0 { next.selected = selected - columns }
        case .down: if selected + columns < count { next.selected = selected + columns }
        case .left: if col > 0 { next.selected = selected - 1 }
        case .right: if col < columns - 1, selected + 1 < count { next.selected = selected + 1 }
        }
        return next
    }
}
