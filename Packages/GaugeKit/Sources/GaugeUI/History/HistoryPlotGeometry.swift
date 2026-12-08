import GaugeCore
import SwiftUI

/// Where a history chart's times and values lie in its plot rectangle, and the paths of its
/// series.
///
/// The chart is drawn as plain paths, not with Swift Charts, whose renderer takes about
/// 200 MB for a moment every time a chart redraws (see ``ChartGeometry``).
struct HistoryPlotGeometry {
    /// The radius of the dot that stands for a bucket with no neighbour to join.
    static let loneRadius: CGFloat = 2.25

    /// Unix seconds along the time axis, left to right.
    let times: ClosedRange<Double>
    /// The value axis, bottom to top.
    let values: ClosedRange<Double>
    let rect: CGRect

    /// Where `value` at `time` (Unix seconds) lies.
    func point(time: Double, value: Double) -> CGPoint {
        ChartGeometry.point(x: time, y: value, xDomain: times, yDomain: values, in: rect)
    }

    /// The x position of `date`.
    func xPosition(of date: Date) -> CGFloat {
        point(time: date.timeIntervalSince1970, value: values.lowerBound).x
    }

    /// The y position of `value`.
    func yPosition(of value: Double) -> CGFloat {
        point(time: times.lowerBound, value: value).y
    }

    /// Unix seconds at the x position `xValue`, or `nil` for a plot without width.
    func time(atX xValue: CGFloat) -> Int64? {
        guard rect.width > 0 else { return nil }
        let fraction = Double((xValue - rect.minX) / rect.width)
        let time = times.lowerBound + fraction * (times.upperBound - times.lowerBound)
        return time.isFinite ? Int64(time) : nil
    }

    /// The line through the averages of `run`, or a dot for a run of one bucket.
    func line(through run: [HistoryMark]) -> Path {
        let points = run.map { point(time: $0.date.timeIntervalSince1970, value: $0.average) }
        guard let first = points.first else { return Path() }
        guard points.count > 1 else {
            let radius = Self.loneRadius
            return Path(
                ellipseIn: CGRect(x: first.x - radius, y: first.y - radius, width: 2 * radius, height: 2 * radius))
        }
        var path = Path()
        path.addLines(points)
        return path
    }

    /// The area between the lows and highs of `run`; empty for a run of one bucket.
    func band(through run: [HistoryMark]) -> Path {
        guard run.count > 1 else { return Path() }
        let upper = run.map { point(time: $0.date.timeIntervalSince1970, value: $0.high) }
        let lower = run.reversed().map { point(time: $0.date.timeIntervalSince1970, value: $0.low) }
        var path = Path()
        path.addLines(upper + lower)
        path.closeSubpath()
        return path
    }
}
