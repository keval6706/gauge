import AppKit

/// The side of the dropdown a hover popover opens on when it fits there.
public enum HoverPopoverSide: Sendable {
    case left
    case right
}

/// Where a hover popover goes: beside the dropdown, its arrow on the dropdown's edge level
/// with the anchor, on the preferred side when it fits.
public enum HoverPopoverPlacement {
    /// Room a popover needs beyond its content: its arrow and margins.
    public static let popoverAllowance: CGFloat = 24

    /// The dropdown edge to open on: the preferred side, unless a popover `width` wide
    /// wouldn't fit there on `screen` (its visible frame); then the other side.
    public static func edge(width: CGFloat, dropdown: CGRect, screen: CGRect, prefers side: HoverPopoverSide)
        -> NSRectEdge
    {
        switch side {
        case .left: dropdown.minX - width - popoverAllowance >= screen.minX ? .minX : .maxX
        case .right: dropdown.maxX + width + popoverAllowance <= screen.maxX ? .maxX : .minX
        }
    }

    /// What the popover points at, in the dropdown content's coordinates: the anchor's height
    /// across the whole content, so the arrow lands on the dropdown's edge, not inside it.
    public static func positioningRect(anchor: CGRect, content: CGRect) -> CGRect {
        CGRect(x: content.minX, y: anchor.minY, width: content.width, height: anchor.height)
    }

    /// `view`'s bounds in screen coordinates.
    @MainActor public static func screenRect(of view: NSView) -> CGRect {
        guard let window = view.window else { return .zero }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}
