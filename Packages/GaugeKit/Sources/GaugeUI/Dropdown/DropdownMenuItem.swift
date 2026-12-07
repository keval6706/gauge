import SwiftUI

/// A command shown at the bottom of a dropdown, below the tiles, like an `NSMenuItem`.
///
/// Features return these from ``Feature/menuItems``; the app appends its own
/// "Gauge Settings…" item and renders each one with ``MenuItemRow``.
public struct DropdownMenuItem: Identifiable, Sendable {
    /// Stable identifier, unique within one dropdown.
    public let id: String
    /// The item's title; end it with "…" when the action opens another window or app.
    public let title: LocalizedStringResource
    /// The keyboard shortcut shown on the right and bound while the dropdown is open.
    public let shortcut: KeyboardShortcut?
    /// What clicking the item does. The dropdown closes afterwards.
    public let action: @MainActor () -> Void

    /// Creates a menu item.
    public init(
        id: String, title: LocalizedStringResource, shortcut: KeyboardShortcut? = nil,
        action: @escaping @MainActor () -> Void
    ) {
        self.id = id
        self.title = title
        self.shortcut = shortcut
        self.action = action
    }
}
