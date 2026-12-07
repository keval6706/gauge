import Testing

@testable import GaugeUI

/// The hover popover's decisions, with no windows and no timers.
@Suite struct HoverPopoverStateTests {
    /// Shows a popover after a hover and returns its number.
    private func shown(_ state: inout HoverPopoverState) -> Int {
        _ = state.anchorHovered(true)
        #expect(state.showDelayPassed())
        return state.didShow()
    }

    @Test func hoveringTheAnchorSchedulesTheShow() {
        var state = HoverPopoverState()
        let result1 = state.anchorHovered(true)
        #expect(result1 == .scheduleShow)
        #expect(state.showDelayPassed())
    }

    @Test func leavingBeforeTheDelayShowsNothing() {
        var state = HoverPopoverState()
        _ = state.anchorHovered(true)
        let result2 = state.anchorHovered(false)
        #expect(result2 == .cancelPending)
        #expect(!state.showDelayPassed())
    }

    @Test func leavingTheAnchorWhileShownSchedulesTheGracePeriod() {
        var state = HoverPopoverState()
        _ = shown(&state)
        #expect(state.isVisible)
        let result3 = state.anchorHovered(false)
        #expect(result3 == .scheduleHide)
        #expect(state.graceDelayPassed())
    }

    /// Moving from the anchor into the popover keeps it open.
    @Test func enteringThePopoverCancelsTheHide() {
        var state = HoverPopoverState()
        _ = shown(&state)
        _ = state.anchorHovered(false)
        let result4 = state.popoverHovered(true)
        #expect(result4 == .cancelPending)
        #expect(!state.graceDelayPassed())
        let result5 = state.popoverHovered(false)
        #expect(result5 == .scheduleHide)
        #expect(state.graceDelayPassed())
    }

    /// Coming back to the anchor during the grace period keeps the popover.
    @Test func reenteringTheAnchorWhileShownCancelsTheHide() {
        var state = HoverPopoverState()
        _ = shown(&state)
        _ = state.anchorHovered(false)
        let result6 = state.anchorHovered(true)
        #expect(result6 == .cancelPending)
        #expect(!state.graceDelayPassed())
    }

    @Test func dismissingForgetsThePopoverHover() {
        var state = HoverPopoverState()
        _ = shown(&state)
        _ = state.popoverHovered(true)
        state.didDismiss()
        #expect(!state.isVisible)
        #expect(!state.isPopoverHovered)
    }

    /// Like nested menus: the first Esc closes the popover, the next reaches the dropdown.
    @Test func escapeClosesThePopoverFirst() {
        var state = HoverPopoverState()
        let ignored = state.escapePressed()
        #expect(!ignored)
        _ = shown(&state)
        let escaped = state.escapePressed()
        #expect(escaped)
    }

    /// After Esc the popover stays closed while the pointer stays on the anchor, since
    /// closing it can make the anchor report the pointer entering again.
    @Test func staysClosedAfterEscapeUntilThePointerLeaves() {
        var state = HoverPopoverState()
        _ = shown(&state)
        _ = state.escapePressed()
        state.didDismiss()
        let result7 = state.anchorHovered(true)
        #expect(result7 == .none)
        #expect(!state.showDelayPassed())
        _ = state.anchorHovered(false)
        let result8 = state.anchorHovered(true)
        #expect(result8 == .scheduleShow)
        #expect(state.showDelayPassed())
    }

    /// Esc pressed with the pointer on the popover, not the graph: moving straight back onto
    /// the graph opens it again.
    @Test func escapeFromThePopoverLetsTheGraphReopenIt() {
        var state = HoverPopoverState()
        _ = shown(&state)
        _ = state.anchorHovered(false)
        _ = state.popoverHovered(true)
        let escaped = state.escapePressed()
        #expect(escaped)
        state.didDismiss()
        let command = state.anchorHovered(true)
        #expect(command == .scheduleShow)
        #expect(state.showDelayPassed())
    }

    @Test func keyCodesOtherThanEscapeAreLeftAlone() {
        #expect(HoverPopoverState.isEscape(53))
        #expect(!HoverPopoverState.isEscape(36))
    }

    /// The prototype's bug: a popover closed by the grace period finishes closing after the
    /// pointer is back on the anchor, and its close must not cancel the reopen.
    @Test func anOldPopoversCloseDoesNotCancelAScheduledReopen() {
        var state = HoverPopoverState()
        let first = shown(&state)
        _ = state.anchorHovered(false)
        #expect(state.graceDelayPassed())
        state.didDismiss()
        let result9 = state.anchorHovered(true)
        #expect(result9 == .scheduleShow)
        #expect(!state.isCurrent(first))
        #expect(state.showDelayPassed())
        let second = state.didShow()
        #expect(second != first)
        #expect(state.isCurrent(second))
        #expect(!state.isCurrent(first))
    }

    /// A popover that closes on its own (not through the controller) is the current one.
    @Test func theShownPopoversCloseIsCurrent() {
        var state = HoverPopoverState()
        let number = shown(&state)
        #expect(state.isCurrent(number))
    }
}
