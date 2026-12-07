import Charts
import SwiftUI

/// The shared Swift Charts body of ``HistoryChart`` and ``MirroredChart``.
///
/// The marks are hidden from accessibility; the chart is one VoiceOver element whose value
/// is the caller's summary of the raw series (not the plotted, stacked or negated values).
struct AreaLineChart: View {
    let points: [StackedPoint]
    let colors: [String: Color]
    let sampleCount: Int
    let domain: ClosedRange<Double>
    let showsCentreLine: Bool
    let label: LocalizedStringResource
    let summary: [String]
    let isAvailable: Bool

    private func clamped(_ value: Double) -> Double {
        min(max(value, domain.lowerBound), domain.upperBound)
    }

    private var accessibilityValue: Text {
        summary.isEmpty
            ? Text("No data", bundle: .module)
            : Text(verbatim: summary.formatted(.list(type: .and, width: .narrow)))
    }

    var body: some View {
        Chart {
            if showsCentreLine {
                RuleMark(y: .value(Text("Value", bundle: .module), 0))
                    .foregroundStyle(Color(nsColor: .separatorColor))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .accessibilityHidden(true)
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
                .accessibilityHidden(true)
                LineMark(
                    x: .value(Text("Sample", bundle: .module), point.index),
                    y: .value(Text("Value", bundle: .module), clamped(point.upper)),
                    series: .value(Text("Series", bundle: .module), point.series)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)
                .accessibilityHidden(true)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartXScale(domain: 0...max(sampleCount - 1, 1))
        .chartYScale(domain: domain)
        .frame(height: 60)
        .dimmedWhenUnavailable(!isAvailable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(accessibilityValue)
    }
}
