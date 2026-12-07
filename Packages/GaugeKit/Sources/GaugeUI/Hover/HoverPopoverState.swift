/// The decisions behind ``HoverPopoverController``, with no windows and no timers.
///
/// Like a submenu: the popover opens once the pointer has rested on the anchor for the show
/// delay, and closes once the pointer has left both the anchor and the popover for the grace
/// period. Esc closes it first; pressed over the anchor, it then stays closed until the pointer
/// leaves the anchor.
public struct HoverPopoverState: Sendable, Equatable {
    /// What the controller does with its pending timer after an event.
    public enum Command: Sendable, Equatable {
        /// Leave the pending timer alone.
        case none
        /// Cancel the pending timer.
        case cancelPending
        /// Replace the pending timer with the show delay.
        case scheduleShow
        /// Replace the pending timer with the grace period.
        case scheduleHide
    }

    /// Whether the pointer is on the anchor.
    public private(set) var isAnchorHovered = false
    /// Whether the pointer is on the popover.
    public private(set) var isPopoverHovered = false
    /// The shown popover's number; nil while none is shown.
    private var shownPopover: Int?
    /// Popovers shown so far; numbers each one.
    private var shownCount = 0
    /// False after Esc until the pointer leaves the anchor.
    private var allowsShow = true

    /// Creates the state of a controller with nothing shown or hovered.
    public init() {}

    /// Whether a popover is shown.
    public var isVisible: Bool { shownPopover != nil }

    /// The pointer entered or left the anchor.
    public mutating func anchorHovered(_ hovering: Bool) -> Command {
        isAnchorHovered = hovering
        if hovering {
            if isVisible { return .cancelPending }
            return allowsShow ? .scheduleShow : .none
        }
        allowsShow = true
        return hideIfLeft()
    }

    /// The pointer entered or left the popover.
    public mutating func popoverHovered(_ hovering: Bool) -> Command {
        isPopoverHovered = hovering
        return hovering ? .cancelPending : hideIfLeft()
    }

    /// The show delay passed: whether to show the popover now.
    public func showDelayPassed() -> Bool {
        isAnchorHovered && allowsShow && !isVisible
    }

    /// The grace period passed: whether to close the popover now.
    public func graceDelayPassed() -> Bool {
        isVisible && !isAnchorHovered && !isPopoverHovered
    }

    /// A popover was shown; returns its number, for ``isCurrent(_:)``.
    public mutating func didShow() -> Int {
        shownCount += 1
        shownPopover = shownCount
        return shownCount
    }

    /// The popover was closed.
    public mutating func didDismiss() {
        shownPopover = nil
        isPopoverHovered = false
    }

    /// Whether popover `number` is the one shown. A popover closed earlier can finish closing
    /// after another was scheduled or shown; its close must not touch them.
    public func isCurrent(_ number: Int) -> Bool {
        shownPopover == number
    }

    /// Esc was pressed: whether the popover takes it (it is shown, so it closes) rather than
    /// the dropdown, as with nested menus. Pressed with the pointer on the anchor, it keeps the
    /// popover closed until the pointer leaves the anchor.
    public mutating func escapePressed() -> Bool {
        guard isVisible else { return false }
        // Only while the pointer is on the anchor: closing can make it report entering again.
        // From the popover, moving back onto the anchor opens it again.
        allowsShow = !isAnchorHovered
        return true
    }

    /// Whether `keyCode` is Esc.
    public static func isEscape(_ keyCode: UInt16) -> Bool {
        keyCode == escapeKeyCode
    }

    private static let escapeKeyCode: UInt16 = 53

    private func hideIfLeft() -> Command {
        isVisible ? .scheduleHide : .cancelPending
    }
}
