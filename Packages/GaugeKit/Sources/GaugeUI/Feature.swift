import GaugeCore
import SwiftUI

/// A self-contained monitoring feature (CPU, memory, ...) hosted by the app.
///
/// Uses `AnyView` rather than associated types so the app can hold `[any Feature]`.
@MainActor
public protocol Feature: AnyObject, HistorySource {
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
    /// `LabeledContent`s. The app places them in a "Dropdown" `Section` of the page's
    /// grouped `Form`, so each top-level view, including each view a `ForEach` expands
    /// into, becomes one row of that section. Don't wrap them in a `Form`, `Section` or
    /// stack.
    var settingsView: AnyView? { get }
    /// Commands shown below the dropdown's tiles, such as "Open Activity Monitor…".
    ///
    /// The app appends its own "Gauge Settings…" item, so don't include one.
    var menuItems: [DropdownMenuItem] { get }
    /// The charts of this feature's history window, top to bottom; empty for no history window.
    var historyCharts: [HistoryChartSpec] { get }
    /// The dropdown the menu bar item `itemID` opens. Defaults to ``detailView``; override it
    /// when the feature's items open different dropdowns.
    func detailView(for itemID: String) -> AnyView
    /// The history charts shown on hover over the graph of `itemID`'s dropdown. Defaults to
    /// ``historyCharts``.
    func historyCharts(for itemID: String) -> [HistoryChartSpec]
    /// The "Dropdown" rows of `itemID`'s Settings page. Defaults to ``settingsView``.
    func settingsView(for itemID: String) -> AnyView?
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

    /// No history window until the feature describes its charts.
    public var historyCharts: [HistoryChartSpec] { [] }

    /// Every item opens the feature's one dropdown.
    public func detailView(for itemID: String) -> AnyView { detailView }

    /// Every item's dropdown shows all of the feature's history charts.
    public func historyCharts(for itemID: String) -> [HistoryChartSpec] { historyCharts }

    /// Every item's Settings page shows the feature's dropdown rows.
    public func settingsView(for itemID: String) -> AnyView? { settingsView }

    /// History is keyed by the feature's own id.
    public var historySourceID: FeatureID { Self.id }

    /// Features report nothing to history until they opt in.
    public func historyValues() -> [HistoryValue] { [] }
}
