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
    /// Builds the item's menu bar label.
    public let label: @MainActor () -> AnyView

    /// Creates a menu bar item.
    public init(
        id: String,
        title: LocalizedStringResource,
        defaultEnabled: Bool,
        label: @escaping @MainActor () -> AnyView
    ) {
        self.id = id
        self.title = title
        self.defaultEnabled = defaultEnabled
        self.label = label
    }
}
