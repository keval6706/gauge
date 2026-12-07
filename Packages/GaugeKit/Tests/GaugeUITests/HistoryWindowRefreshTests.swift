import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

private func chart(_ id: String, keys: [String]) -> HistoryChartSpec {
    HistoryChartSpec(
        id: id, title: "Chart",
        layout: .lines(keys.map { HistoryLine(seriesKey: $0, label: "Line", color: .blue) }),
        scale: .fixed(0...1), format: { "\($0)" })
}

private let cpu = [chart("cpu", keys: ["cpu.total"])]
private let network = [chart("network", keys: ["net.up", "net.down"])]

@Suite @MainActor struct HistoryWindowRefreshTests {
    @Test func takesTheRangeAsABinding() {
        _ = HistoryWindowView(charts: cpu, range: .constant(.hour), load: { _, _ in .off }, openSettings: {})
    }

    @Test func refreshKeyChangesWhenTheChartsChangeAtTheSameRange() {
        #expect(HistoryRefreshKey(range: .day, charts: cpu) != HistoryRefreshKey(range: .day, charts: network))
        #expect(HistoryRefreshKey(range: .day, charts: cpu) == HistoryRefreshKey(range: .day, charts: cpu))
    }

    @Test func refreshKeyChangesWhenTheSeriesChangeUnderTheSameChartID() {
        let other = [chart("cpu", keys: ["cpu.user"])]
        #expect(HistoryRefreshKey(range: .day, charts: cpu) != HistoryRefreshKey(range: .day, charts: other))
    }

    @Test func refreshKeyChangesWithTheRange() {
        #expect(HistoryRefreshKey(range: .day, charts: cpu) != HistoryRefreshKey(range: .hour, charts: cpu))
    }

    @Test func loadedDataIsClearedWhenTheChartsChange() {
        let loaded = HistoryWindowView.Loaded(
            result: .points([:]), key: HistoryRefreshKey(range: .day, charts: cpu), now: .now)
        #expect(HistoryWindowView.carriedOver(loaded, into: HistoryRefreshKey(range: .day, charts: network)) == nil)
    }

    @Test func loadedDataIsKeptWhenOnlyTheRangeChanges() {
        let loaded = HistoryWindowView.Loaded(
            result: .points([:]), key: HistoryRefreshKey(range: .day, charts: cpu), now: .now)
        #expect(HistoryWindowView.carriedOver(loaded, into: HistoryRefreshKey(range: .week, charts: cpu)) != nil)
    }
}
