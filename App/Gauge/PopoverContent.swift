import GaugeUI
import SwiftUI

/// A feature's dropdown: its detail view, a hairline separator, then menu items like an
/// `NSMenu` — the feature's own items followed by "Gauge Settings…" (⌘,). ⌘Q quits.
///
/// The popover is exactly as tall as this view; the detail view caps itself for the screen
/// the popover opens on, read from `visibleHeight`, leaving room for the menu items, whose
/// count (the feature's plus "Gauge Settings…") it reads from `dropdownMenuItemCount`.
struct PopoverContent: View {
    let detail: AnyView
    let menuItems: [DropdownMenuItem]
    /// The visible height of the status item's screen, set each time the popover is shown.
    let visibleHeight: CGFloat?
    /// Shows the feature's history on hover over its graph; nil while it can't be shown.
    let historyHover: ShowHistoryOnHoverAction?
    /// Told the content's height whenever it changes, so the popover can follow it.
    var heightChanged: (@MainActor (CGFloat) -> Void)?
    /// Closes the popover after a menu item's action runs.
    let dismiss: @MainActor () -> Void

    @Environment(\.openSettings) private var openSettings

    /// Space between the separator and the first menu item.
    private static let separatorBottomPadding: CGFloat = 5
    /// Space below the last menu item, like the inset at the end of an `NSMenu`.
    private static let bottomPadding: CGFloat = 5

    /// A copy of this content for a popover opening on a screen `visibleHeight` points tall.
    func onScreen(ofVisibleHeight visibleHeight: CGFloat?) -> PopoverContent {
        PopoverContent(
            detail: detail, menuItems: menuItems, visibleHeight: visibleHeight, historyHover: historyHover,
            heightChanged: heightChanged, dismiss: dismiss)
    }

    /// A copy of this content whose graph shows history on hover with `historyHover`, or
    /// doesn't when nil.
    func showingHistory(_ historyHover: ShowHistoryOnHoverAction?) -> PopoverContent {
        PopoverContent(
            detail: detail, menuItems: menuItems, visibleHeight: visibleHeight, historyHover: historyHover,
            heightChanged: heightChanged, dismiss: dismiss)
    }

    /// A copy of this content that tells `heightChanged` its height whenever it changes.
    func reportingHeight(to heightChanged: @escaping @MainActor (CGFloat) -> Void) -> PopoverContent {
        PopoverContent(
            detail: detail, menuItems: menuItems, visibleHeight: visibleHeight, historyHover: historyHover,
            heightChanged: heightChanged, dismiss: dismiss)
    }

    var body: some View {
        VStack(spacing: 0) {
            detail
            Divider()
                .padding(.horizontal, 14)
                .padding(.bottom, Self.separatorBottomPadding)
            ForEach(menuItems + [settingsItem]) { item in
                MenuItemRow(item: item, dismiss: dismiss)
            }
        }
        .padding(.bottom, Self.bottomPadding)
        .frame(width: DropdownContainer<EmptyView, EmptyView>.width)
        // Lay out at the content's own height, not the popover's, and keep it at the top
        // while the popover follows that height (DropdownPopoverController). Laid out
        // at the popover's height mid-animation, a dropdown would switch to scrolling.
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in heightChanged?(height) }
        .frame(maxHeight: .infinity, alignment: .top)
        .environment(\.dropdownVisibleHeight, visibleHeight)
        .environment(\.dropdownMenuItemCount, menuItems.count + 1)
        .environment(\.showHistoryOnHover, historyHover)
        .background { quitShortcut }
    }

    /// The app's own item, after the feature's.
    private var settingsItem: DropdownMenuItem {
        let openSettings = openSettings
        return DropdownMenuItem(
            id: "app.settings", title: "Gauge Settings…", shortcut: KeyboardShortcut(",", modifiers: .command)
        ) {
            SettingsActivation.open(with: openSettings)
        }
    }

    /// Binds ⌘Q while the popover is key; invisible and hidden from accessibility.
    private var quitShortcut: some View {
        Button {
            NSApp.terminate(nil)
        } label: {
            Color.clear
                .frame(width: 0, height: 0)
        }
        .buttonStyle(.plain)
        .keyboardShortcut("q")
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}
