import CoreGraphics
import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

@Suite struct HistoryPlotGeometryTests {
    private static let geometry = HistoryPlotGeometry(
        times: 1_000...2_000, values: 0...1, rect: CGRect(x: 10, y: 20, width: 200, height: 100))

    private static func mark(_ time: Int64, low: Double, average: Double, high: Double, lone: Bool = false)
        -> HistoryMark
    {
        HistoryMark(
            id: HistoryMark.Key(seriesIndex: 0, time: time), series: "cpu#0", color: .blue,
            date: Date(timeIntervalSince1970: TimeInterval(time)), low: low, average: average, high: high,
            isLone: lone)
    }

    @Test func timeRunsLeftToRightAndValueBottomToTop() {
        #expect(Self.geometry.point(time: 1_000, value: 0) == CGPoint(x: 10, y: 120))
        #expect(Self.geometry.point(time: 2_000, value: 1) == CGPoint(x: 210, y: 20))
        #expect(Self.geometry.point(time: 1_500, value: 0.25) == CGPoint(x: 110, y: 95))
    }

    @Test func timeAtXIsTheInverseOfXForTime() {
        #expect(Self.geometry.time(atX: 110) == 1_500)
        #expect(Self.geometry.time(atX: 10) == 1_000)
        #expect(Self.geometry.xPosition(of: Date(timeIntervalSince1970: 1_750)) == 160)
    }

    @Test func aPlotWithoutWidthHasNoTimeUnderThePointer() {
        let flat = HistoryPlotGeometry(times: 1_000...2_000, values: 0...1, rect: .zero)
        #expect(flat.time(atX: 5) == nil)
    }

    @Test func theLineJoinsTheAveragesWithStraightPieces() {
        let run = [Self.mark(1_000, low: 0, average: 0.5, high: 1), Self.mark(2_000, low: 0, average: 1, high: 1)]
        let line = Self.geometry.line(through: run)
        #expect(line.boundingRect == CGRect(x: 10, y: 20, width: 200, height: 50))
        #expect(line.currentPoint == CGPoint(x: 210, y: 20))
    }

    @Test func theBandCoversLowToHigh() {
        let run = [1_000, 2_000].map { Self.mark($0, low: 0.25, average: 0.5, high: 0.75) }
        let band = Self.geometry.band(through: run)
        #expect(band.boundingRect == CGRect(x: 10, y: 45, width: 200, height: 50))
        #expect(band.contains(CGPoint(x: 110, y: 70)))
        #expect(!band.contains(CGPoint(x: 110, y: 30)))
    }

    @Test func aLoneMarkDrawsADotAndNoBand() {
        let run = [Self.mark(1_500, low: 0.4, average: 0.5, high: 0.6, lone: true)]
        let dot = Self.geometry.line(through: run)
        #expect(dot.boundingRect.midX == 110)
        #expect(dot.boundingRect.midY == 70)
        #expect(dot.boundingRect.width == 2 * HistoryPlotGeometry.loneRadius)
        #expect(Self.geometry.band(through: run).isEmpty)
    }

    @Test func theModelGroupsItsMarksIntoRuns() {
        let line = HistoryLine(seriesKey: "cpu", label: "CPU", color: .blue)
        let spec = HistoryChartSpec(
            id: "test", title: "Test", layout: .lines([line]), scale: .fixed(0...1), format: { "\($0)" })
        let points = [0, 60, 120, 1_000, 1_060].map {
            HistoryPoint(time: Int64($0), min: 0.1, average: 0.2, max: 0.3, count: 1)
        }
        let model = HistoryChartModel(spec: spec, range: .day, points: ["cpu": points])
        #expect(model.runs.map(\.marks.count) == [3, 2])
        #expect(model.runs.map(\.id) == ["cpu#0", "cpu#1"])
    }
}
