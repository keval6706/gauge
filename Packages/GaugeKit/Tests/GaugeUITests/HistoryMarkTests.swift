import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

private func point(_ time: Int64, min: Double = 0.1, average: Double = 0.2, max: Double = 0.3) -> HistoryPoint {
    HistoryPoint(time: time, min: min, average: average, max: max, count: 1)
}

private let cpu = HistoryLine(seriesKey: "cpu", label: "CPU", color: .blue)
private let up = HistoryLine(seriesKey: "up", label: "Upload", color: .red)
private let down = HistoryLine(seriesKey: "down", label: "Download", color: .blue)

private func spec(_ layout: HistoryChartSpec.Layout, scale: HistoryScale = .fixed(0...1)) -> HistoryChartSpec {
    HistoryChartSpec(id: "test", title: "Test", layout: layout, scale: scale, format: { "\($0)" })
}

@Suite struct HistoryMarkTests {
    @Test func aLoneBucketIsMarkedSoItStillDraws() {
        // .day splits runs more than 180 s apart.
        let model = HistoryChartModel(
            spec: spec(.lines([cpu])), range: .day, points: ["cpu": [point(0), point(1_000)]])
        #expect(model.marks.map(\.series) == ["cpu#0", "cpu#1"])
        #expect(model.marks.allSatisfy { $0.isLone })
    }

    @Test func runsSplitAtGapsIntoNumberedSeries() {
        let points = ["cpu": [0, 60, 120, 1_000, 1_060].map { point($0) }]
        let model = HistoryChartModel(spec: spec(.lines([cpu])), range: .day, points: points)
        #expect(model.marks.map(\.series) == ["cpu#0", "cpu#0", "cpu#0", "cpu#1", "cpu#1"])
        #expect(!model.marks.contains { $0.isLone })
    }

    @Test func mirroredDownIsNegatedWithLowAndHighSwapped() throws {
        let points = ["up": [point(0, min: 1, average: 2, max: 3)], "down": [point(0, min: 1, average: 2, max: 3)]]
        let model = HistoryChartModel(
            spec: spec(.mirrored(up: up, down: down), scale: .peak(floor: 1)), range: .day, points: points)
        let upper = try #require(model.marks.first { $0.series == "up#0" })
        let lower = try #require(model.marks.first { $0.series == "down#0" })
        #expect([upper.low, upper.average, upper.high] == [1, 2, 3])
        #expect([lower.low, lower.average, lower.high] == [-3, -2, -1])
    }

    @Test func valuesAreClampedToAFixedDomain() throws {
        let model = HistoryChartModel(
            spec: spec(.lines([cpu])), range: .day, points: ["cpu": [point(0, min: -0.2, average: 0.5, max: 1.5)]])
        let mark = try #require(model.marks.first)
        #expect([mark.low, mark.average, mark.high] == [0, 0.5, 1])
    }

    @Test func markIDsAreSeriesIndexAndTime() {
        let points = ["up": [point(0), point(60)], "down": [point(0)]]
        let model = HistoryChartModel(
            spec: spec(.mirrored(up: up, down: down), scale: .peak(floor: 1)), range: .day, points: points)
        #expect(
            model.marks.map(\.id) == [
                HistoryMark.Key(seriesIndex: 0, time: 0), HistoryMark.Key(seriesIndex: 0, time: 60),
                HistoryMark.Key(seriesIndex: 1, time: 0),
            ])
    }

    @Test func modelKeepsOnlyFiniteBucketsAndPrecomputesTheRest() {
        let points = ["cpu": [point(0), point(60, average: .nan), point(120, average: 0.4, max: 0.9)]]
        let chart = spec(.lines([cpu]))
        let model = HistoryChartModel(spec: chart, range: .day, points: points)
        #expect(model.buckets["cpu"]?.map(\.time) == [0, 120])
        #expect(model.domain == 0...1)
        #expect(model.summary == HistoryChartMath.summary(chart, points: model.buckets))
    }
}

@Suite struct HistoryDomainGuardTests {
    @Test func aZeroFloorStillGivesAPeakAxisWithHeight() {
        #expect(HistoryChartMath.domain(.peak(floor: 0), layout: .lines([cpu]), points: [:]) == 0...1)
        let zeros = ["cpu": [point(0, min: 0, average: 0, max: 0)]]
        #expect(HistoryChartMath.domain(.peak(floor: 0), layout: .lines([cpu]), points: zeros) == 0...1)
    }

    @Test func aZeroFloorStillGivesASignedAxisWithHeight() {
        #expect(HistoryChartMath.domain(.signedPeak(floor: 0), layout: .lines([cpu]), points: [:]) == -1...1)
    }
}

@Suite struct HistoryAccessibilityLabelTests {
    @Test(arguments: [
        (HistoryRange.hour, "Network history, last hour"), (.day, "Network history, last 24 hours"),
        (.week, "Network history, last 7 days"), (.month, "Network history, last 30 days"),
    ])
    func labelUsesOnePhrasePerRange(range: HistoryRange, expected: String) {
        #expect(HistoryAudioGraph.label(title: "Network", range: range) == expected)
    }
}
