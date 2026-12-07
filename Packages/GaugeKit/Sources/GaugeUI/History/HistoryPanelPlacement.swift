import CoreGraphics

/// Where the history panel goes beside the dropdown (spec §5.9).
///
/// All rects are AppKit screen coordinates (origin bottom-left, y up).
public enum HistoryPanelPlacement {
    /// Space between the dropdown and the panel: none, so the panel sits flush against it.
    public static let gap: CGFloat = 0

    /// The panel frame of `size` beside `anchor`, top edges aligned.
    ///
    /// Left of the anchor when that fits in `visible`, else right of it, else clamped
    /// inside `visible`.
    ///
    /// - Parameters:
    ///   - size: The panel's frame size.
    ///   - anchor: The dropdown's visible box: the popover window's content view frame in
    ///     screen coordinates, not the popover window frame (which includes the arrow and
    ///     shadow margins).
    ///   - visible: The screen's visible frame.
    public static func frame(size: CGSize, beside anchor: CGRect, in visible: CGRect) -> CGRect {
        let left = anchor.minX - gap - size.width
        let right = anchor.maxX + gap
        let originX: CGFloat
        if left >= visible.minX {
            originX = left
        } else if right + size.width <= visible.maxX {
            originX = right
        } else {
            originX = clamp(left, from: visible.minX, to: visible.maxX - size.width)
        }
        // Too tall for the screen: keep the title bar on screen rather than the bottom edge.
        let originY = min(max(anchor.maxY - size.height, visible.minY), visible.maxY - size.height)
        return CGRect(origin: CGPoint(x: originX, y: originY), size: size)
    }

    /// `value` kept within `lower...upper`, preferring `lower` (the leading edge) when the panel is too wide to fit.
    private static func clamp(_ value: CGFloat, from lower: CGFloat, to upper: CGFloat) -> CGFloat {
        max(lower, min(value, upper))
    }
}
