import Charts
import SwiftUI

/// One line in a dropdown graph: its identity, colour and samples, oldest first.
public struct ChartSeries: Identifiable, Sendable {
    /// Stable identifier, unique within one chart, for example "user".
    public let id: String
    /// The series colour; use a ``GaugeColor`` member.
    public let color: Color
    /// The samples, oldest first. Series of different lengths are aligned on the newest sample.
    public let values: [Double]

    /// Creates a series.
    public init(id: String, color: Color, values: [Double]) {
        self.id = id
        self.color = color
        self.values = values
    }
}

/// A plotted sample: the band from `lower` to `upper` at `index` for one series.
public struct StackedPoint: Hashable, Sendable {
    /// The ``ChartSeries/id`` the point belongs to.
    public let series: String
    /// The sample's position on the shared time axis (0 is the oldest sample of the longest series).
    public let index: Int
    /// Bottom of the band: the total of the series drawn below it, or the baseline.
    public let lower: Double
    /// Top of the band.
    public let upper: Double

    /// Creates a point.
    public init(series: String, index: Int, lower: Double, upper: Double) {
        self.series = series
        self.index = index
        self.lower = lower
        self.upper = upper
    }
}

/// The graph tile's history: Swift Charts area + line per series, about 60 pt tall, no axes.
///
/// With `stacked`, each series sits on top of the ones before it (CPU system on user);
/// otherwise every series is drawn from the bottom of `range`, overlapping.
public struct HistoryChart: View {
    private let series: [ChartSeries]
    private let range: ClosedRange<Double>
    private let stacked: Bool

    /// Creates a history chart.
    ///
    /// - Parameters:
    ///   - series: The series to draw, bottom to top.
    ///   - range: The y-axis domain; values outside it are clamped.
    ///   - stacked: Whether series accumulate on top of each other.
    public init(series: [ChartSeries], range: ClosedRange<Double>, stacked: Bool) {
        self.series = series
        self.range = range
        self.stacked = stacked
    }

    /// Cumulative bands per sample index, series in order, aligned on the newest sample.
    ///
    /// Non-finite samples are skipped and add nothing to the series above them.
    public nonisolated static func stackedPoints(_ series: [ChartSeries]) -> [StackedPoint] {
        let length = series.map(\.values.count).max() ?? 0
        var totals = [Double](repeating: 0, count: length)
        var points: [StackedPoint] = []
        for line in series {
            for (index, value) in aligned(line.values, length: length) {
                let lower = totals[index]
                totals[index] = lower + value
                points.append(StackedPoint(series: line.id, index: index, lower: lower, upper: lower + value))
            }
        }
        return points
    }

    /// Bands from `baseline` to each sample, aligned on the newest sample.
    nonisolated static func overlaidPoints(_ series: [ChartSeries], baseline: Double) -> [StackedPoint] {
        let length = series.map(\.values.count).max() ?? 0
        return series.flatMap { line in
            aligned(line.values, length: length).map { index, value in
                StackedPoint(series: line.id, index: index, lower: baseline, upper: value)
            }
        }
    }

    /// The finite samples of `values` with their index on an axis of `length` samples.
    nonisolated static func aligned(_ values: [Double], length: Int) -> [(index: Int, value: Double)] {
        let offset = length - values.count
        return values.enumerated().compactMap { index, value in
            value.isFinite ? (offset + index, value) : nil
        }
    }

    /// The chart.
    public var body: some View {
        AreaLineChart(
            points: stacked
                ? Self.stackedPoints(series) : Self.overlaidPoints(series, baseline: range.lowerBound),
            colors: Dictionary(series.map { ($0.id, $0.color) }, uniquingKeysWith: { first, _ in first }),
            sampleCount: series.map(\.values.count).max() ?? 0,
            domain: range,
            showsCentreLine: false)
    }
}

/// The shared Swift Charts body of ``HistoryChart`` and ``MirroredChart``.
struct AreaLineChart: View {
    let points: [StackedPoint]
    let colors: [String: Color]
    let sampleCount: Int
    let domain: ClosedRange<Double>
    let showsCentreLine: Bool

    private func clamped(_ value: Double) -> Double {
        min(max(value, domain.lowerBound), domain.upperBound)
    }

    var body: some View {
        Chart {
            if showsCentreLine {
                RuleMark(y: .value(Text("Value", bundle: .module), 0))
                    .foregroundStyle(Color(nsColor: .separatorColor))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(points, id: \.self) { point in
                let color = colors[point.series] ?? .accentColor
                AreaMark(
                    x: .value(Text("Sample", bundle: .module), point.index),
                    yStart: .value(Text("Value", bundle: .module), clamped(point.lower)),
                    yEnd: .value(Text("Value", bundle: .module), clamped(point.upper)),
                    series: .value(Text("Series", bundle: .module), point.series)
                )
                .foregroundStyle(color.opacity(0.3))
                .interpolationMethod(.monotone)
                LineMark(
                    x: .value(Text("Sample", bundle: .module), point.index),
                    y: .value(Text("Value", bundle: .module), clamped(point.upper)),
                    series: .value(Text("Series", bundle: .module), point.series)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartXScale(domain: 0...max(sampleCount - 1, 1))
        .chartYScale(domain: domain)
        .frame(height: 60)
        .accessibilityLabel(Text("History", bundle: .module))
    }
}
