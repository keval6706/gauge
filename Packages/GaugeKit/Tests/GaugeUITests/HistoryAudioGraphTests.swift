import Accessibility
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct HistoryAudioGraphTests {
    @Test func descriptorHasOneSeriesPerLine() throws {
        let spec = HistoryChartSpec(
            id: "network", title: "Network",
            layout: .mirrored(
                up: HistoryLine(seriesKey: "up", label: "Upload", color: .red),
                down: HistoryLine(seriesKey: "down", label: "Download", color: .blue)),
            scale: .peak(floor: 1), format: { "\($0)" })
        let points = [
            "up": [100, 160, 220].map { HistoryPoint(time: $0, min: 1, average: 2, max: 3, count: 1) },
            "down": [130, 190].map { HistoryPoint(time: $0, min: 4, average: 5, max: 6, count: 1) },
        ]
        let graph = HistoryAudioGraph(title: spec.title, range: .day, spec: spec, points: points)
        let descriptor = graph.makeChartDescriptor()
        #expect(descriptor.series.count == 2)
        let xAxis = try #require(descriptor.xAxis as? AXNumericDataAxisDescriptor)
        #expect(xAxis.range == 100...220)
    }
}
