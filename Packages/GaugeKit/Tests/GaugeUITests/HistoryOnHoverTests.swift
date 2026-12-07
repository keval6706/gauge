import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// The hover entry point: inert without an action, the popover's size per chart count, and
/// the range kept for the session.
@Suite @MainActor struct HistoryOnHoverTests {
    private static func chart(_ id: String) -> HistoryChartSpec {
        HistoryChartSpec(
            id: id, title: "Chart",
            layout: .lines([HistoryLine(seriesKey: "\(id).value", label: "Line", color: .blue)]),
            scale: .peak(floor: 1), format: { "\($0)" })
    }

    private static func action(feature: FeatureID, charts: [HistoryChartSpec]) -> ShowHistoryOnHoverAction {
        ShowHistoryOnHoverAction(
            feature: feature, charts: charts, selection: HistoryRangeSelection(), load: { _, _ in .points([:]) },
            openSettings: {})
    }

    /// Whether hosting `view` puts a hover tracking view in the hierarchy.
    private func tracksHover(_ view: some View) -> Bool {
        let host = NSHostingView(rootView: view.frame(width: 100, height: 40))
        host.frame = CGRect(x: 0, y: 0, width: 100, height: 40)
        host.layoutSubtreeIfNeeded()
        return Self.contains(HoverTracker.TrackingView.self, in: host)
    }

    private static func contains(_ type: NSView.Type, in view: NSView) -> Bool {
        view.subviews.contains { Swift.type(of: $0) == type || contains(type, in: $0) }
    }

    @Test func withoutAnActionTheViewIsUnchanged() {
        #expect(!tracksHover(Color.clear.showsHistoryOnHover(of: "cpu")))
    }

    @Test func withAnActionForTheFeatureTheViewTracksHover() {
        let view = Color.clear.showsHistoryOnHover(of: "cpu")
            .environment(\.showHistoryOnHover, Self.action(feature: "cpu", charts: [Self.chart("a")]))
        #expect(tracksHover(view))
    }

    @Test func anActionForAnotherFeatureLeavesTheViewUnchanged() {
        let view = Color.clear.showsHistoryOnHover(of: "cpu")
            .environment(\.showHistoryOnHover, Self.action(feature: "disk", charts: [Self.chart("a")]))
        #expect(!tracksHover(view))
    }

    @Test func anActionWithoutChartsLeavesTheViewUnchanged() {
        let view = Color.clear.showsHistoryOnHover(of: "cpu")
            .environment(\.showHistoryOnHover, Self.action(feature: "cpu", charts: []))
        #expect(!tracksHover(view))
    }

    /// About 300 pt for one chart and 200 pt more for each extra chart, 460 pt wide.
    @Test func sizeGrowsByTwoHundredPerExtraChart() {
        #expect(HistoryHoverLayout.size(chartCount: 1, visibleHeight: 900) == CGSize(width: 460, height: 300))
        #expect(HistoryHoverLayout.size(chartCount: 2, visibleHeight: 900) == CGSize(width: 460, height: 500))
        #expect(HistoryHoverLayout.size(chartCount: 3, visibleHeight: 900) == CGSize(width: 460, height: 700))
        #expect(HistoryHoverLayout.size(chartCount: 0, visibleHeight: 900) == CGSize(width: 460, height: 300))
    }

    /// Never taller than the screen's visible height, less the popover's arrow and margins.
    @Test func sizeIsClampedToTheVisibleHeight() {
        let height = 600 - HoverPopoverPlacement.popoverAllowance
        #expect(HistoryHoverLayout.size(chartCount: 2, visibleHeight: 600) == CGSize(width: 460, height: 500))
        #expect(HistoryHoverLayout.size(chartCount: 4, visibleHeight: 600) == CGSize(width: 460, height: height))
    }

    @Test func theRangeStartsAtTwentyFourHours() {
        #expect(HistoryRangeSelection().range == .day)
    }
}
