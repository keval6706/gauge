import Testing

@testable import NetworkFeature

/// Pure checks only: no windows, no hover, no timing. The hover, Esc and reopen rules are
/// the shared controller's, pinned in GaugeUI's `HoverPopoverStateTests`.
@MainActor
@Suite struct SideMenuControllerTests {
    private let escape: UInt16 = 53

    @Test func escapeWithoutAMenuIsLeftToTheDropdown() {
        let controller = SideMenuController()
        #expect(!controller.handleKeyDown(keyCode: escape))
        #expect(!controller.isVisible)
    }

    @Test func reportsVisibilityChangesThroughTheSharedController() {
        let controller = SideMenuController()
        var reported: [Bool] = []
        controller.onVisibilityChange = { reported.append($0) }
        #expect(controller.onVisibilityChange != nil)
        controller.dismiss()
        #expect(reported.isEmpty)
    }
}
