import GaugeCore
import SwiftUI

/// A single item a feature can show in the menu bar.
@MainActor
public struct MenuBarItem: Identifiable {
    /// Unique identifier of the item.
    public let id: String
    /// User-visible title shown in settings.
    public let title: LocalizedStringResource
    /// Whether the item is shown before the user customises anything.
    public let defaultEnabled: Bool
    /// Display styles the item can render; never empty, and the first is the default.
    public let supportedStyles: [MenuBarStyle]
    /// Builds the item's menu bar label for the given style.
    public let label: @MainActor (MenuBarStyle) -> AnyView

    /// Creates a menu bar item. An empty `supportedStyles` falls back to `[.value]`.
    public init(
        id: String,
        title: LocalizedStringResource,
        defaultEnabled: Bool,
        supportedStyles: [MenuBarStyle],
        label: @escaping @MainActor (MenuBarStyle) -> AnyView
    ) {
        self.id = id
        self.title = title
        self.defaultEnabled = defaultEnabled
        self.supportedStyles = supportedStyles.isEmpty ? [.value] : supportedStyles
        self.label = label
    }

    /// Returns `stored` if this item supports it, otherwise the item's default style.
    public func resolvedStyle(_ stored: MenuBarStyle?) -> MenuBarStyle {
        guard let stored, supportedStyles.contains(stored) else { return defaultStyle }
        return stored
    }

    /// The style saved in `settings` for this item, resolved with `resolvedStyle(_:)`.
    public func storedStyle(in settings: SettingsStore) -> MenuBarStyle {
        resolvedStyle(settings.style(itemID: id, default: defaultStyle))
    }

    /// The first supported style (`init` guarantees there is one).
    private var defaultStyle: MenuBarStyle { supportedStyles.first ?? .value }
}
