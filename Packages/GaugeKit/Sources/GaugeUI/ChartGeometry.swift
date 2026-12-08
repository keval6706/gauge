import SwiftUI

/// The geometry of Gauge's live graphs, which are drawn as plain paths.
///
/// They are not built on Swift Charts: its renderer keeps about 200 MB of Metal surfaces in
/// use whenever a chart redraws, which a graph that redraws on every sampler tick does all
/// the time. Lines are smoothed the same way (monotone cubic interpolation), so a curve
/// never rises above or dips below the samples it joins.
enum ChartGeometry {
    /// One cubic Bézier piece of a curve, from the previous point to `end`.
    struct Segment: Equatable {
        let control1: CGPoint
        let control2: CGPoint
        let end: CGPoint
    }

    /// Where the value (`xValue`, `yValue`) lies in `rect`: `xDomain` runs left to right and `yDomain`
    /// bottom to top. An empty domain puts every value at its start.
    static func point(
        x xValue: Double, y yValue: Double, xDomain: ClosedRange<Double>, yDomain: ClosedRange<Double>,
        in rect: CGRect
    ) -> CGPoint {
        CGPoint(
            x: rect.minX + fraction(xValue, in: xDomain) * rect.width,
            y: rect.maxY - fraction(yValue, in: yDomain) * rect.height)
    }

    /// How far `value` is along `domain`, from 0 to 1 for a value inside it.
    static func fraction(_ value: Double, in domain: ClosedRange<Double>) -> CGFloat {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0, value.isFinite else { return 0 }
        return CGFloat((value - domain.lowerBound) / span)
    }

    /// The slope of the smoothed curve at each of `points`, which must run left to right.
    ///
    /// Flat at every peak and trough, and never steeper than the neighbouring samples allow
    /// (Fritsch–Carlson), so the curve stays between the samples it joins.
    static func tangents(_ points: [CGPoint]) -> [CGFloat] {
        guard points.count > 1 else { return points.map { _ in 0 } }
        let widths = zip(points, points.dropFirst()).map { $1.x - $0.x }
        let slopes = zip(zip(points, points.dropFirst()), widths).map { pair, width in
            width > 0 ? (pair.1.y - pair.0.y) / width : 0
        }
        guard slopes.count > 1 else { return [slopes[0], slopes[0]] }
        let inner = (1..<slopes.count).map { index in
            innerTangent(
                before: slopes[index - 1], after: slopes[index], widthBefore: widths[index - 1],
                widthAfter: widths[index])
        }
        let first = (3 * slopes[0] - inner[0]) / 2
        let last = (3 * slopes[slopes.count - 1] - inner[inner.count - 1]) / 2
        return [first] + inner + [last]
    }

    private static func innerTangent(
        before: CGFloat, after: CGFloat, widthBefore: CGFloat, widthAfter: CGFloat
    ) -> CGFloat {
        guard before * after > 0, widthBefore + widthAfter > 0 else { return 0 }
        let weighted = (before * widthAfter + after * widthBefore) / (widthBefore + widthAfter)
        let limit = min(abs(before), abs(after), abs(weighted) / 2)
        return (before > 0 ? 2 : -2) * limit
    }

    /// The smoothed curve through `points` as Bézier pieces, one per gap between points.
    static func segments(through points: [CGPoint]) -> [Segment] {
        guard points.count > 1 else { return [] }
        let tangents = tangents(points)
        return (1..<points.count).map { index in
            let start = points[index - 1]
            let end = points[index]
            let third = (end.x - start.x) / 3
            return Segment(
                control1: CGPoint(x: start.x + third, y: start.y + tangents[index - 1] * third),
                control2: CGPoint(x: end.x - third, y: end.y - tangents[index] * third), end: end)
        }
    }

    /// The smoothed line through `points`; empty with fewer than two.
    static func line(through points: [CGPoint]) -> Path {
        guard let first = points.first, points.count > 1 else { return Path() }
        var path = Path()
        path.move(to: first)
        for segment in segments(through: points) {
            path.addCurve(to: segment.end, control1: segment.control1, control2: segment.control2)
        }
        return path
    }

    /// The closed area between the smoothed curves through `upper` and `lower`, which hold
    /// the same samples' top and bottom edges; empty with fewer than two samples.
    static func band(upper: [CGPoint], lower: [CGPoint]) -> Path {
        guard let lowerFirst = lower.first, let lowerLast = lower.last, upper.count > 1, lower.count > 1
        else { return Path() }
        var path = line(through: upper)
        path.addLine(to: lowerLast)
        // The lower edge runs back to the start, so each piece is walked in reverse.
        let pieces = segments(through: lower)
        for index in pieces.indices.reversed() {
            let start = index == 0 ? lowerFirst : pieces[index - 1].end
            path.addCurve(to: start, control1: pieces[index].control2, control2: pieces[index].control1)
        }
        path.closeSubpath()
        return path
    }
}
