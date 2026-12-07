import AppKit
import GaugeCore
import Observation
import SwiftUI

/// The range picked in the history popover, kept for the session across opens and items
/// (spec §5.9).
@MainActor
@Observable
public final class HistoryRangeSelection {
    /// The selected range; 24 Hours until the user picks another.
    public var range: HistoryRange = .day

    /// A selection at 24 Hours.
    public init() {}
}

/// Shows a feature's history beside its dropdown while the pointer rests on the dropdown's
/// graph. The app puts one in each dropdown's environment while that feature's history can be
/// shown: history is on, the store is open and the feature has history charts.
public struct ShowHistoryOnHoverAction {
    /// The feature whose history this shows.
    public let feature: FeatureID
    /// The feature's history charts, top to bottom.
    public let charts: [HistoryChartSpec]
    /// The range, shared by every dropdown so it is kept for the session.
    public let selection: HistoryRangeSelection
    let load: HistoryLoader
    let openSettings: @MainActor () -> Void

    /// Creates an action showing `charts` of `feature`.
    ///
    /// - Parameters:
    ///   - selection: The range, shared by every dropdown so it is kept for the session.
    ///   - load: Fetches the buckets of the charts' series for a range.
    ///   - openSettings: Opens the settings page with the "Keep history" control.
    public init(
        feature: FeatureID, charts: [HistoryChartSpec], selection: HistoryRangeSelection,
        load: @escaping HistoryLoader, openSettings: @escaping @MainActor () -> Void
    ) {
        self.feature = feature
        self.charts = charts
        self.selection = selection
        self.load = load
        self.openSettings = openSettings
    }
}

private struct ShowHistoryOnHoverKey: EnvironmentKey {
    static var defaultValue: ShowHistoryOnHoverAction? { nil }
}

extension EnvironmentValues {
    /// Shows a feature's history on hover; `nil` (the default) when it can't be shown.
    public var showHistoryOnHover: ShowHistoryOnHoverAction? {
        get { self[ShowHistoryOnHoverKey.self] }
        set { self[ShowHistoryOnHoverKey.self] = newValue }
    }
}

extension View {
    /// Shows `feature`'s history beside the dropdown while the pointer rests on this graph
    /// (spec §5.9).
    ///
    /// Without a ``EnvironmentValues/showHistoryOnHover`` action for `feature` the view is
    /// unchanged.
    public func showsHistoryOnHover(of feature: FeatureID) -> some View {
        modifier(ShowsHistoryOnHover(feature: feature))
    }
}

/// The history popover's size.
public enum HistoryHoverLayout {
    /// The popover's width.
    public static let width: CGFloat = 460
    /// The popover's height for one chart.
    public static let oneChartHeight: CGFloat = 300
    /// The height added for each chart after the first.
    public static let extraChartHeight: CGFloat = 200

    /// The content size for `chartCount` charts, no taller than a screen `visibleHeight` tall
    /// leaves room for, after the popover's arrow and margins.
    public static func size(chartCount: Int, visibleHeight: CGFloat) -> CGSize {
        let extraCharts = CGFloat(max(chartCount - 1, 0))
        let height = oneChartHeight + extraChartHeight * extraCharts
        return CGSize(width: width, height: min(height, visibleHeight - HoverPopoverPlacement.popoverAllowance))
    }
}

/// Tracks the hover on the graph when the environment has an action for `feature`.
private struct ShowsHistoryOnHover: ViewModifier {
    let feature: FeatureID
    @Environment(\.showHistoryOnHover) private var action
    @State private var popover = HistoryHoverPopover()

    func body(content: Content) -> some View {
        if let action, action.feature == feature, !action.charts.isEmpty {
            content
                .background {
                    HoverTracker { hovering, view in popover.anchorHovered(hovering, anchor: view, action: action) }
                        #if DEBUG
                            .background { HistoryHoverDemoAnchor(feature: feature, popover: popover, action: action) }
                        #endif
                }
                .onDisappear { popover.dismiss() }
        } else {
            content
        }
    }
}

/// One graph's history popover, showing the action it was last hovered with.
@MainActor
final class HistoryHoverPopover {
    private var action: ShowHistoryOnHoverAction?
    private lazy var controller = HoverPopoverController<HistoryHoverContent>(prefers: .left) { [weak self] visible in
        guard let action = self?.action, !action.charts.isEmpty else { return nil }
        return HistoryHoverContent(
            action: action,
            size: HistoryHoverLayout.size(chartCount: action.charts.count, visibleHeight: visible.height))
    }

    /// The pointer entered or left the graph, whose tracking view is `anchor`.
    func anchorHovered(_ hovering: Bool, anchor: NSView, action: ShowHistoryOnHoverAction) {
        self.action = action
        controller.anchorHovered(hovering, anchor: anchor)
    }

    /// Closes the popover at once.
    func dismiss() {
        controller.dismiss()
    }
}

/// The popover's content: the history view at its size, bound to the session's range.
struct HistoryHoverContent: View {
    let action: ShowHistoryOnHoverAction
    let size: CGSize

    var body: some View {
        @Bindable var selection = action.selection
        HistoryWindowView(
            charts: action.charts, range: $selection.range, load: action.load, openSettings: action.openSettings
        )
        .frame(width: size.width, height: size.height)
    }
}
