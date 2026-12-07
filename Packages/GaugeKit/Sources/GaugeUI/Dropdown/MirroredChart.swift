import SwiftUI

/// A two-way history graph: `up` above a centre line and `down` mirrored below it.
///
/// Used for paired rates such as network download/upload and disk read/write, so both
/// directions share one time axis and one scale.
public struct MirroredChart: View {
    private let upSeries: ChartSeries
    private let downSeries: ChartSeries
    private let range: ClosedRange<Double>

    /// Creates a mirrored chart.
    ///
    /// - Parameters:
    ///   - up: The series drawn above the centre line.
    ///   - down: The series drawn below it.
    ///   - range: The magnitude domain for both halves, for example `0...peak`; the chart
    ///     spans `-range.upperBound...range.upperBound`.
    public init(up upSeries: ChartSeries, down downSeries: ChartSeries, range: ClosedRange<Double>) {
        self.upSeries = upSeries
        self.downSeries = downSeries
        self.range = range
    }

    /// `values` negated, so they plot below the centre line.
    public nonisolated static func mirroredValues(_ values: [Double]) -> [Double] {
        values.map { -$0 }
    }

    /// The chart.
    public var body: some View {
        let clampedUp = upSeries.values.map { min(max($0, range.lowerBound), range.upperBound) }
        let clampedDown = downSeries.values.map { min(max($0, range.lowerBound), range.upperBound) }
        let above = ChartSeries(id: upSeries.id, color: upSeries.color, values: clampedUp)
        let below = ChartSeries(id: downSeries.id, color: downSeries.color, values: Self.mirroredValues(clampedDown))
        AreaLineChart(
            points: HistoryChart.overlaidPoints([above, below], baseline: 0),
            colors: [upSeries.id: upSeries.color, downSeries.id: downSeries.color],
            sampleCount: max(upSeries.values.count, downSeries.values.count),
            domain: -range.upperBound...range.upperBound,
            showsCentreLine: true)
    }
}
