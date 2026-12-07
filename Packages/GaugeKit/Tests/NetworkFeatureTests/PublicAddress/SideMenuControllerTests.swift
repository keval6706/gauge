import Testing

@testable import NetworkFeature

/// Pure checks only: no windows, no hover, no timing.
@MainActor
@Suite struct SideMenuControllerTests {
    private let escape: UInt16 = 53
    private let returnKey: UInt16 = 36

    /// Like nested menus: the first Esc closes the side menu, the next reaches the dropdown.
    @Test func escapeClosesTheSideMenuFirst() {
        #expect(SideMenuController.consumesKey(escape, menuVisible: true))
        #expect(!SideMenuController.consumesKey(escape, menuVisible: false))
        #expect(!SideMenuController.consumesKey(returnKey, menuVisible: true))
    }

    @Test func escapeWithoutAMenuIsLeftToTheDropdown() {
        let controller = SideMenuController()
        #expect(!controller.handleKeyDown(keyCode: escape))
        #expect(!controller.isVisible)
    }

    /// After Esc the menu doesn't come back while the pointer stays on the row, so the
    /// next Esc reaches the dropdown.
    @Test func staysClosedAfterEscapeUntilThePointerLeavesTheRow() {
        var gate = SideMenuReopenGate()
        #expect(gate.allowsShow)
        gate.escaped()
        #expect(!gate.allowsShow)
        gate.rowExited()
        #expect(gate.allowsShow)
    }
}
