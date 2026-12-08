import CoreGraphics
import SwiftUI
import Testing

@testable import GaugeUI

@Suite struct ChartGeometryTests {
    private let rect = CGRect(x: 10, y: 20, width: 100, height: 50)

    @Test func pointMapsDomainsOntoTheRectWithValuesGrowingUpwards() {
        let low = ChartGeometry.point(x: 0, y: 0, xDomain: 0...4, yDomain: 0...1, in: rect)
        let high = ChartGeometry.point(x: 4, y: 1, xDomain: 0...4, yDomain: 0...1, in: rect)
        let middle = ChartGeometry.point(x: 2, y: 0.5, xDomain: 0...4, yDomain: 0...1, in: rect)
        #expect(low == CGPoint(x: 10, y: 70))
        #expect(high == CGPoint(x: 110, y: 20))
        #expect(middle == CGPoint(x: 60, y: 45))
    }

    @Test func pointInAnEmptyDomainStaysAtTheOrigin() {
        let point = ChartGeometry.point(x: 3, y: 3, xDomain: 3...3, yDomain: 3...3, in: rect)
        #expect(point == CGPoint(x: 10, y: 70))
    }

    @Test func tangentsFollowAStraightLine() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 2), CGPoint(x: 2, y: 4)]
        #expect(ChartGeometry.tangents(points) == [2, 2, 2])
    }

    @Test func tangentIsFlatAtAPeakSoTheCurveNeverOvershoots() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 5), CGPoint(x: 2, y: 0)]
        #expect(ChartGeometry.tangents(points)[1] == 0)
    }

    @Test func controlPointsStayBetweenTheirSegmentsEnds() {
        let ys: [CGFloat] = [0, 1, 9, 9.5, 2, 2, 7, 0]
        let points = ys.enumerated().map { CGPoint(x: CGFloat($0.offset) * 3, y: $0.element) }
        let segments = ChartGeometry.segments(through: points)
        #expect(segments.count == points.count - 1)
        for (index, segment) in segments.enumerated() {
            let range = min(points[index].y, points[index + 1].y)...max(points[index].y, points[index + 1].y)
            #expect(range.contains(segment.control1.y))
            #expect(range.contains(segment.control2.y))
            #expect(segment.end == points[index + 1])
        }
    }

    @Test func lineNeedsTwoPoints() {
        #expect(ChartGeometry.line(through: []).isEmpty)
        #expect(ChartGeometry.line(through: [CGPoint(x: 1, y: 1)]).isEmpty)
        let line = ChartGeometry.line(through: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 5)])
        #expect(line.boundingRect == CGRect(x: 0, y: 0, width: 10, height: 5))
    }

    @Test func bandClosesBetweenItsEdges() {
        let upper = [CGPoint(x: 0, y: 2), CGPoint(x: 10, y: 4)]
        let lower = [CGPoint(x: 0, y: 10), CGPoint(x: 10, y: 10)]
        let band = ChartGeometry.band(upper: upper, lower: lower)
        #expect(band.boundingRect == CGRect(x: 0, y: 2, width: 10, height: 8))
        #expect(band.contains(CGPoint(x: 5, y: 8)))
        #expect(!band.contains(CGPoint(x: 5, y: 1)))
        #expect(ChartGeometry.band(upper: [upper[0]], lower: [lower[0]]).isEmpty)
    }

    @Test func sparklinePathSpansTheRectAndSkipsMissingSamples() {
        let frame = CGRect(x: 0, y: 0, width: 30, height: 10)
        let points = Sparkline.plotted(values: [0, .nan, 1, 0.5], range: 0...1)
        let path = Sparkline.path(points: points, count: 4, range: 0...1, in: frame)
        #expect(path.boundingRect == frame)
        #expect(Sparkline.path(points: [], count: 0, range: 0...1, in: frame).isEmpty)
    }

    @Test func areaLineSeriesKeepTheirOrderAndPoints() {
        let points = [
            StackedPoint(series: "user", index: 0, lower: 0, upper: 1),
            StackedPoint(series: "user", index: 1, lower: 0, upper: 2),
            StackedPoint(series: "system", index: 1, lower: 2, upper: 3),
        ]
        let grouped = AreaLineChart.grouped(points)
        #expect(grouped.map(\.series) == ["user", "system"])
        #expect(grouped.map(\.points.count) == [2, 1])
    }
}
