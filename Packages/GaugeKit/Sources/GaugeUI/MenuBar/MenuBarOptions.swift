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
    /// Colour, graph width and text size and weight; ``MenuBarAppearance/standard`` draws
    /// the item as the menu bar's own text.
    public var appearance: MenuBarAppearance

    /// Creates options.
    public init(
        style: MenuBarStyle, showValue: Bool, warningEnabled: Bool, warningThreshold: Double,
        appearance: MenuBarAppearance = .standard
    ) {
        self.style = style
        self.showValue = showValue
        self.warningEnabled = warningEnabled
        self.warningThreshold = warningThreshold
        self.appearance = appearance
    }
}

extension MenuBarItem {
    /// The item's options saved in `settings`, using the item's defaults for anything
    /// never set. The style is resolved with `resolvedStyle(_:)`; an item without a
    /// `warningRule` never warns.
    public func options(in settings: SettingsStore) -> MenuBarOptions {
        options(in: settings, instanceID: id)
    }

    /// The options of this item's instance `instanceID` (see ``MenuBarInstanceID``): its own
    /// style, value and appearance, and the warning every instance of the item shares.
    public func options(in settings: SettingsStore, instanceID: String) -> MenuBarOptions {
        MenuBarOptions(
            style: resolvedStyle(settings.style(itemID: instanceID, default: defaultStyle)),
            showValue: settings.showValue(itemID: instanceID),
            warningEnabled: warningRule.map {
                settings.warningEnabled(itemID: warningSettingsID, default: $0.defaultEnabled)
            } ?? false,
            warningThreshold: warningRule.map { settings.warningThreshold(itemID: warningSettingsID, rule: $0) } ?? 0,
            appearance: settings.appearance(itemID: instanceID))
    }

    /// `options` with the style ``styleOverride`` picks now, if it picks a supported one.
    public func liveOptions(_ options: MenuBarOptions) -> MenuBarOptions {
        guard let style = styleOverride?(), supportedStyles.contains(style) else { return options }
        var live = options
        live.style = style
        return live
    }
}
