/// A hover popover that can be closed by another one opening.
@MainActor
protocol HoverPopoverDismissing: AnyObject {
    func dismiss()
}

/// Keeps one hover popover shown at a time across Gauge, as with menus: opening one closes
/// the one already shown. Rows next to each other otherwise kept their popovers open together,
/// and the newer one opening over the older left the older one thinking the pointer was still
/// on it, so it never closed.
@MainActor
enum HoverPopoverRegistry {
    private(set) static weak var shown: (any HoverPopoverDismissing)?

    /// `popover` is about to show: close any other shown first.
    static func willShow(_ popover: any HoverPopoverDismissing) {
        if let shown, shown !== popover { shown.dismiss() }
        shown = popover
    }

    /// `popover` closed.
    static func didDismiss(_ popover: any HoverPopoverDismissing) {
        if shown === popover { shown = nil }
    }

    /// Forgets the shown popover without closing it, for tests.
    static func reset() { shown = nil }
}
