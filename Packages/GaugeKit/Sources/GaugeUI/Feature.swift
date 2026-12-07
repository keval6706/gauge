import GaugeCore
import SwiftUI

/// A self-contained monitoring feature (CPU, memory, ...) hosted by the app.
///
/// Uses `AnyView` rather than associated types so the app can hold `[any Feature]`.
@MainActor
public protocol Feature: AnyObject {
    /// Stable identifier used for settings and ordering.
    static var id: FeatureID { get }
    /// User-visible name of the feature.
    static var displayName: LocalizedStringResource { get }
    /// SF Symbol name representing the feature, shown beside its name in Settings.
    static var symbolName: String { get }
    /// Whether the feature can run on this machine.
    var isAvailable: Bool { get }
    /// Items this feature contributes to the menu bar.
    var menuBarItems: [MenuBarItem] { get }
    /// The popover detail view.
    var detailView: AnyView { get }
    /// Optional rows for the "Dropdown" group of the feature's Settings pages.
    ///
    /// Return bare rows: `Toggle`s, ``SettingsPicker``s (not bare `Picker`s) and
    /// `LabeledContent`s. Each top-level view, including each view a `ForEach` expands
    /// into, is one row with a separator between neighbours (see ``SettingsRows``), so
    /// don't wrap them in a `Form`, `Section` or stack. The app supplies the group and its
    /// "Dropdown" header.
    var settingsView: AnyView? { get }
    /// Commands shown below the dropdown's tiles, such as "Open Activity Monitor…".
    ///
    /// The app appends its own "Gauge Settings…" item, so don't include one.
    var menuItems: [DropdownMenuItem] { get }
    /// Begins sampling by subscribing to the shared sampler.
    func start(sampler: Sampler)
    /// Stops sampling and releases subscriptions.
    func stop()
    /// Called when the detail view becomes visible.
    func detailDidOpen()
    /// Called when the detail view is dismissed.
    func detailDidClose()
}

extension Feature {
    /// The conforming type's `id`, reachable from an `any Feature` value.
    public var featureID: FeatureID { Self.id }

    /// No extra menu items: the dropdown shows only the app's own "Gauge Settings…".
    public var menuItems: [DropdownMenuItem] { [] }
}
