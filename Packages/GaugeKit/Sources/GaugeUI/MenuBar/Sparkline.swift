import SwiftUI

/// A compact, axis-less line graph of recent values, drawn as one path (see ``ChartGeometry``).
public struct Sparkline: View {
    /// A plotted sample: its position in the input and its clamped value.
    struct Point: Equatable, Sendable {
        let index: Int
        let value: Double
    }

    private static let lineWidth: CGFloat = 2

    private let values: [Double]
    private let range: ClosedRange<Double>

    /// Creates a sparkline of `values`, clamped into `range`.
    public init(values: [Double], range: ClosedRange<Double>) {
        self.values = values
        self.range = range
    }

    /// Clamps values into `range`, dropping non-finite ones (their index is still consumed).
    nonisolated static func plotted(values: [Double], range: ClosedRange<Double>) -> [Point] {
        values.enumerated().compactMap { index, value in
            value.isFinite
                ? Point(index: index, value: min(max(value, range.lowerBound), range.upperBound))
                : nil
        }
    }

    /// The line through `points` in `rect`, for an input of `count` samples spanning its width.
    nonisolated static func path(
        points: [Point], count: Int, range: ClosedRange<Double>, in rect: CGRect
    ) -> Path {
        let xDomain = 0...Double(max(count - 1, 1))
        return ChartGeometry.line(
            through: points.map {
                ChartGeometry.point(x: Double($0.index), y: $0.value, xDomain: xDomain, yDomain: range, in: rect)
            })
    }

    /// The sparkline.
    public var body: some View {
        let points = Self.plotted(values: values, range: range)
        SparklineShape(points: points, count: values.count, range: range)
            .stroke(.tint, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
            .accessibilityElement()
            .accessibilityLabel(Text("Trend", bundle: .module))
            .accessibilityValue(points.last.map { Text($0.value, format: .number) } ?? Text("No data", bundle: .module))
    }
}

private struct SparklineShape: Shape {
    let points: [Sparkline.Point]
    let count: Int
    let range: ClosedRange<Double>

    func path(in rect: CGRect) -> Path {
        Sparkline.path(points: points, count: count, range: range, in: rect)
    }
}
