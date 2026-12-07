import Charts
import SwiftUI

/// A compact, axis-less line chart of recent values, built on Swift Charts.
public struct Sparkline: View {
    /// A plotted sample: its position in the input and its clamped value.
    struct Point: Equatable, Sendable {
        let index: Int
        let value: Double
    }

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

    /// The sparkline chart.
    public var body: some View {
        let points = Self.plotted(values: values, range: range)
        Chart(points, id: \.index) { point in
            LineMark(
                x: .value(Text("Sample", bundle: .module), point.index),
                y: .value(Text("Value", bundle: .module), point.value)
            )
            .interpolationMethod(.monotone)
        }
        .foregroundStyle(.tint)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...max(values.count - 1, 1))
        .chartYScale(domain: range)
        .accessibilityLabel(Text("Trend", bundle: .module))
        .accessibilityValue(points.last.map { Text($0.value, format: .number) } ?? Text("No data", bundle: .module))
    }
}
