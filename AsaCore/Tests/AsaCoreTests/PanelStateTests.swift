import Testing
@testable import AsaCore

struct PanelStateTests {
    @Test func listMovesDownAndStopsAtEnd() {
        let s = PanelState(count: 3, columns: 1, selected: 2)
        #expect(s.moved(.down).selected == 2)
        #expect(s.moved(.up).selected == 1)
    }

    @Test func gridMovesByRow() {
        let s = PanelState(count: 10, columns: 4, selected: 1)
        #expect(s.moved(.down).selected == 5)
        #expect(s.moved(.down).moved(.up).selected == 1)
    }

    @Test func gridDownOnLastRowStays() {
        #expect(PanelState(count: 10, columns: 4, selected: 8).moved(.down).selected == 8)
    }

    @Test func gridRightStopsAtLastItem() {
        #expect(PanelState(count: 10, columns: 4, selected: 9).moved(.right).selected == 9)
    }

    @Test func gridRightStopsAtRowEnd() {
        #expect(PanelState(count: 10, columns: 3, selected: 2).moved(.right).selected == 2)
    }

    @Test func gridLeftStopsAtRowStart() {
        #expect(PanelState(count: 10, columns: 3, selected: 3).moved(.left).selected == 3)
    }

    @Test func emptyListKeepsZero() {
        let s = PanelState(count: 0, columns: 3, selected: 0)
        for d in [MoveDirection.up, .down, .left, .right] { #expect(s.moved(d).selected == 0) }
    }
}
