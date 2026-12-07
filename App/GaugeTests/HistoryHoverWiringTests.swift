import AppKit
import Foundation
import GaugeCore
import GaugeUI
import HistoryKit
import SwiftUI
import Testing

@testable import Gauge

/// Pins how the dropdowns show history on hover: only while history is on, the store is open
/// and the feature has charts; one range for the whole session; and the recorder's answer
/// mapped onto what the history view draws.
@MainActor
@Suite(.serialized)
final class HistoryHoverWiringTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.HistoryHoverWiringTests"

    private func makeController(recorder: HistoryRecorder?) -> StatusBarController {
        StatusBarController(features: [], settings: settings, sampler: Sampler(), historyRecorder: recorder)
    }

    /// A recorder with history on whose store has been opened.
    private func openRecorder() async -> HistoryRecorder {
        let recorder = HistoryRecorder(sources: [], isEnabled: true) { EmptyHistoryStore() }
        recorder.start(sampler: Sampler())
        _ = await recorder.points(seriesKeys: [], range: .hour)
        return recorder
    }

    @Test func hoverShowsHistoryOnlyOnceTheStoreIsOpen() async {
        let recorder = HistoryRecorder(sources: [], isEnabled: true) { EmptyHistoryStore() }
        let controller = makeController(recorder: recorder)
        #expect(controller.historyHoverAction(for: ChartFeature(chartCount: 1)) == nil)
        recorder.start(sampler: Sampler())
        _ = await recorder.points(seriesKeys: [], range: .hour)
        #expect(recorder.isAvailable)
        let action = controller.historyHoverAction(for: ChartFeature(chartCount: 1))
        #expect(action?.feature == ChartFeature.id)
        #expect(action?.charts.count == 1)
        recorder.stop()
    }

    @Test func hoverDoesNothingForAFeatureWithoutCharts() async {
        let recorder = await openRecorder()
        #expect(makeController(recorder: recorder).historyHoverAction(for: ChartFeature(chartCount: 0)) == nil)
        recorder.stop()
    }

    @Test func hoverDoesNothingWhileHistoryIsOff() {
        let recorder = HistoryRecorder(sources: [], isEnabled: false) { EmptyHistoryStore() }
        #expect(makeController(recorder: recorder).historyHoverAction(for: ChartFeature(chartCount: 1)) == nil)
    }

    @Test func hoverDoesNothingWithoutARecorder() {
        #expect(makeController(recorder: nil).historyHoverAction(for: ChartFeature(chartCount: 1)) == nil)
    }

    /// One range for the session: 24 Hours at first, and a pick in one dropdown's popover is
    /// what every other dropdown's popover opens at.
    @Test func everyDropdownSharesTheSessionsRange() async throws {
        let recorder = await openRecorder()
        let controller = makeController(recorder: recorder)
        let first = try #require(controller.historyHoverAction(for: ChartFeature(chartCount: 1)))
        let second = try #require(controller.historyHoverAction(for: OtherChartFeature()))
        #expect(first.selection === second.selection)
        #expect(first.selection.range == .day)
        first.selection.range = .week
        #expect(controller.historyHoverAction(for: OtherChartFeature())?.selection.range == .week)
        recorder.stop()
    }

    @Test func loadResultMapsTheRecorderOutcome() {
        let points = ["a": [HistoryPoint(time: 0, min: 1, average: 1, max: 1, count: 1)]]
        guard case .points(let mapped) = HistoryHoverLoading.loadResult(.success(points)) else {
            Issue.record("Expected points")
            return
        }
        #expect(mapped == points)
        guard case .off = HistoryHoverLoading.loadResult(.failure(.off)) else {
            Issue.record("Expected off")
            return
        }
        guard case .unavailable = HistoryHoverLoading.loadResult(.failure(.unavailable)) else {
            Issue.record("Expected unavailable")
            return
        }
    }

    @Test func theLoaderReadsTheRecorder() async {
        let off = HistoryRecorder(sources: [], isEnabled: false) { EmptyHistoryStore() }
        guard case .off = await HistoryHoverLoading.loader(recorder: off)(["a"], .day) else {
            Issue.record("Expected off")
            return
        }
        let recorder = await openRecorder()
        guard case .points(let points) = await HistoryHoverLoading.loader(recorder: recorder)(["a"], .day) else {
            Issue.record("Expected points")
            return
        }
        #expect(points.isEmpty)
        recorder.stop()
    }
}

/// A store with no rows.
private actor EmptyHistoryStore: HistoryStoring {
    func write(_ buckets: [SeriesBucket], flushedThrough: Int64, now: Int64) {}
    func points(seriesKeys: [String], range: HistoryRange, from start: Int64, to end: Int64)
        -> [String: [HistoryPoint]]
    { [:] }
    func purge(after now: Int64) {}
    func lastWriteTime() -> Int64? { nil }
    func clear() {}
    func deleteFiles() {}
}

/// A feature with `chartCount` history charts.
@MainActor
private final class ChartFeature: Feature {
    static let id: FeatureID = "charts"
    static let displayName: LocalizedStringResource = "Charts"
    static let symbolName = "circle"

    let isAvailable = true
    private let chartCount: Int

    init(chartCount: Int) {
        self.chartCount = chartCount
    }

    var historyCharts: [HistoryChartSpec] {
        (0..<chartCount).map { index in
            HistoryChartSpec(
                id: "chart\(index)", title: "Chart",
                layout: .lines([HistoryLine(seriesKey: "charts.\(index)", label: "Line", color: .blue)]),
                scale: .peak(floor: 1), format: { "\($0)" })
        }
    }

    var menuBarItems: [MenuBarItem] { [] }
    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}

/// Another feature with two history charts.
@MainActor
private final class OtherChartFeature: Feature {
    static let id: FeatureID = "others"
    static let displayName: LocalizedStringResource = "Others"
    static let symbolName = "circle"

    let isAvailable = true

    var historyCharts: [HistoryChartSpec] {
        ["a", "b"].map { key in
            HistoryChartSpec(
                id: key, title: "Chart",
                layout: .lines([HistoryLine(seriesKey: "others.\(key)", label: "Line", color: .blue)]),
                scale: .peak(floor: 1), format: { "\($0)" })
        }
    }

    var menuBarItems: [MenuBarItem] { [] }
    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}
