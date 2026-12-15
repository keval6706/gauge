import Testing

@testable import GaugeUI

@MainActor
private final class FakePopover: HoverPopoverDismissing {
    var dismissCount = 0
    func dismiss() {
        dismissCount += 1
        HoverPopoverRegistry.didDismiss(self)
    }
}

/// Only one hover popover shows at a time: two address rows' menus used to stay open
/// together, the older one stuck when the newer one opened over it.
@MainActor
@Suite(.serialized)
struct HoverPopoverRegistryTests {
    init() { HoverPopoverRegistry.reset() }

    @Test func showingAnotherPopoverClosesTheShownOne() {
        let first = FakePopover()
        let second = FakePopover()
        HoverPopoverRegistry.willShow(first)
        HoverPopoverRegistry.willShow(second)
        #expect(first.dismissCount == 1)
        #expect(second.dismissCount == 0)
        #expect(HoverPopoverRegistry.shown === second)
    }

    @Test func showingTheSamePopoverAgainKeepsIt() {
        let popover = FakePopover()
        HoverPopoverRegistry.willShow(popover)
        HoverPopoverRegistry.willShow(popover)
        #expect(popover.dismissCount == 0)
        #expect(HoverPopoverRegistry.shown === popover)
    }

    @Test func dismissingForgetsOnlyThatPopover() {
        let first = FakePopover()
        let second = FakePopover()
        HoverPopoverRegistry.willShow(first)
        HoverPopoverRegistry.didDismiss(second)
        #expect(HoverPopoverRegistry.shown === first)
        first.dismiss()
        #expect(HoverPopoverRegistry.shown == nil)
    }
}
