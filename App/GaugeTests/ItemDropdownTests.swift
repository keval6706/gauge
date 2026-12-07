import AppKit
import Foundation
import GaugeCore
import GaugeUI
import HistoryKit
import SwiftUI
import Testing

@testable import Gauge

/// Pins that each menu bar item's dropdown shows the history of that item only, for a
/// feature (like Sensors) whose items open different dropdowns.
@MainActor
@Suite(.serialized)
final class ItemDropdownTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore

    init() {
        defaults = UserDefaults(suiteName: Self.suiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.ItemDropdownTests"

    /// A recorder with history on whose store has been opened.
    private func openRecorder() async -> HistoryRecorder {
        let recorder = HistoryRecorder(sources: [], isEnabled: true) { NoRowsHistoryStore() }
        recorder.start(sampler: Sampler())
        _ = await recorder.points(seriesKeys: [], range: .hour)
        return recorder
    }

    @Test func eachItemsHoverShowsOnlyItsOwnCharts() async {
        let recorder = await openRecorder()
        let feature = TwoItemFeature()
        let controller = StatusBarController(
            features: [feature], settings: settings, sampler: Sampler(), historyRecorder: recorder)
        #expect(controller.historyHoverAction(for: feature, itemID: "left")?.charts.map(\.id) == ["left"])
        #expect(controller.historyHoverAction(for: feature, itemID: "right")?.charts.map(\.id) == ["right"])
        #expect(controller.historyHoverAction(for: feature, itemID: "left")?.feature == TwoItemFeature.id)
        // Without an item, the hover shows every chart of the feature, as before.
        #expect(controller.historyHoverAction(for: feature)?.charts.map(\.id) == ["left", "right"])
        recorder.stop()
    }

    /// Each status item's popover is built from its own item's dropdown.
    @Test func eachStatusItemBuildsItsOwnItemsDropdown() {
        let feature = TwoItemFeature()
        let controller = StatusBarController(features: [feature], settings: settings, sampler: Sampler())
        controller.reload()
        #expect(Set(feature.detailRequests) == ["left", "right"])
        #expect(feature.detailRequests.count == 2)
        controller.reload()
        // Nothing changed, so no popover is rebuilt.
        #expect(feature.detailRequests.count == 2)
        settings.setEnabled(false, itemID: "left")
        settings.setEnabled(false, itemID: "right")
        controller.reload()
    }

    @Test func anItemWithoutChartsHasNoHover() async {
        let recorder = await openRecorder()
        let feature = TwoItemFeature()
        let controller = StatusBarController(
            features: [feature], settings: settings, sampler: Sampler(), historyRecorder: recorder)
        #expect(controller.historyHoverAction(for: feature, itemID: "none") == nil)
        recorder.stop()
    }
}

/// A store with no rows.
private actor NoRowsHistoryStore: HistoryStoring {
    func write(_ buckets: [SeriesBucket], flushedThrough: Int64, now: Int64) {}
    func points(seriesKeys: [String], range: HistoryRange, from start: Int64, to end: Int64)
        -> [String: [HistoryPoint]]
    { [:] }
    func purge(after now: Int64) {}
    func lastWriteTime() -> Int64? { nil }
    func clear() {}
    func deleteFiles() {}
}

/// A feature whose "left" and "right" items each have their own history chart, recording
/// which item each dropdown is built for.
@MainActor
private final class TwoItemFeature: Feature {
    static let id: FeatureID = "twoItems"
    static let displayName: LocalizedStringResource = "Two Items"
    static let symbolName = "circle"

    let isAvailable = true

    var historyCharts: [HistoryChartSpec] { [chart("left"), chart("right")] }

    func historyCharts(for itemID: String) -> [HistoryChartSpec] {
        historyCharts.filter { $0.id == itemID }
    }

    private func chart(_ id: String) -> HistoryChartSpec {
        HistoryChartSpec(
            id: id, title: "Chart",
            layout: .lines([HistoryLine(seriesKey: "twoItems.\(id)", label: "Line", color: .blue)]),
            scale: .peak(floor: 1), format: { "\($0)" })
    }

    /// The item ids `detailView(for:)` was asked for, in order.
    private(set) var detailRequests: [String] = []

    func detailView(for itemID: String) -> AnyView {
        detailRequests.append(itemID)
        return detailView
    }

    var menuBarItems: [MenuBarItem] {
        ["left", "right"].map { id in
            MenuBarItem(
                id: id, title: "Item", caption: "Item", symbolName: Self.symbolName, tint: .gray,
                defaultEnabled: true,
                reading: { MenuBarReading(valueText: nil, fraction: nil, warningValue: nil) })
        }
    }

    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}
