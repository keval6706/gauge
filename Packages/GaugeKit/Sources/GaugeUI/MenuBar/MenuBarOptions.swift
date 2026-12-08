import GaugeCore

/// The user's display choices for one menu bar item.
public struct MenuBarOptions: Sendable, Equatable {
    /// The style to render.
    public var style: MenuBarStyle
    /// Whether graph, ring and bar styles show the value next to the graphic.
    public var showValue: Bool
    /// Whether the item turns red past `warningThreshold`.
    public var warningEnabled: Bool
    /// The threshold passed to the item's `WarningRule`.
    public var warningThreshold: Double

    /// Creates options.
    public init(style: MenuBarStyle, showValue: Bool, warningEnabled: Bool, warningThreshold: Double) {
        self.style = style
        self.showValue = showValue
        self.warningEnabled = warningEnabled
        self.warningThreshold = warningThreshold
    }
}

extension MenuBarItem {
    /// The item's options saved in `settings`, using the item's defaults for anything
    /// never set. The style is resolved with `resolvedStyle(_:)`; an item without a
    /// `warningRule` never warns.
    public func options(in settings: SettingsStore) -> MenuBarOptions {
        MenuBarOptions(
            style: resolvedStyle(settings.style(itemID: id, default: defaultStyle)),
            showValue: settings.showValue(itemID: id),
            warningEnabled: warningRule.map {
                settings.warningEnabled(itemID: warningSettingsID, default: $0.defaultEnabled)
            } ?? false,
            warningThreshold: warningRule.map { settings.warningThreshold(itemID: warningSettingsID, rule: $0) } ?? 0)
    }
}
