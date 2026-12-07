import Charts
import GaugeCore
import SwiftUI

/// One section of the history window: a headline title, the chart and its legend.
struct HistoryChartView: View {
    let spec: HistoryChartSpec
    let range: HistoryRange
    let points: [String: [HistoryPoint]]
    /// The right edge of the time axis: when the points were loaded.
    let now: Date
    @State var hoverTime: Int64?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(spec.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            chart
                .frame(minHeight: 100, maxHeight: .infinity)
            LegendRow(items: legendItems)
        }
    }

    private var domain: ClosedRange<Double> {
        HistoryChartMath.domain(spec.scale, layout: spec.layout, points: points)
    }

    private var isMirrored: Bool {
        if case .mirrored = spec.layout { return true }
        return false
    }

    private var showsZeroRule: Bool {
        if case .signedPeak = spec.scale { return true }
        return isMirrored
    }

    private var hover: HistoryHover? {
        hoverTime.flatMap { HistoryHover(spec: spec, range: range, points: points, time: $0) }
    }

    private var chart: some View {
        let hover = hover
        return Chart {
            if showsZeroRule {
                RuleMark(y: .value(Text("Value", bundle: .module), 0))
                    .foregroundStyle(Color(nsColor: .separatorColor))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(HistoryMark.marks(spec: spec, range: range, points: points, domain: domain)) { mark in
                AreaMark(
                    x: .value(Text("Time", bundle: .module), mark.date),
                    yStart: .value(Text("Value", bundle: .module), mark.low),
                    yEnd: .value(Text("Value", bundle: .module), mark.high),
                    series: .value(Text("Series", bundle: .module), mark.series)
                )
                .foregroundStyle(mark.color.opacity(0.2))
                LineMark(
                    x: .value(Text("Time", bundle: .module), mark.date),
                    y: .value(Text("Value", bundle: .module), mark.average),
                    series: .value(Text("Series", bundle: .module), mark.series)
                )
                .foregroundStyle(mark.color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
            if let hover {
                RuleMark(x: .value(Text("Time", bundle: .module), hover.date))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(
                        position: .top, spacing: 0,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) {
                        HistoryHoverAnnotation(hover: hover, style: HistoryChartMath.timeStyle(for: range))
                    }
            }
        }
        .chartXScale(domain: now.addingTimeInterval(-TimeInterval(range.retention))...now)
        .chartYScale(domain: domain)
        .chartLegend(.hidden)
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(verbatim: spec.format(isMirrored ? abs(number) : number))
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        hoverTime = Self.time(at: phase, proxy: proxy, geometry: geometry)
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: HistoryAudioGraph.label(title: spec.title, range: range)))
        .accessibilityValue(accessibilityValue)
        .accessibilityChartDescriptor(HistoryAudioGraph(title: spec.title, range: range, spec: spec, points: points))
    }

    private var accessibilityValue: Text {
        let summary = HistoryChartMath.summary(spec, points: points)
        return summary.isEmpty
            ? Text("No data", bundle: .module)
            : Text(verbatim: summary.formatted(.list(type: .and, width: .narrow)))
    }

    /// Each series' value at the hovered bucket, or its latest value.
    private var legendItems: [LegendItem] {
        let hover = hover
        return spec.lines.map { line in
            let point =
                hover?.entries.first { $0.line.seriesKey == line.seriesKey }?.point
                ?? (hover == nil ? points[line.seriesKey]?.last { $0.average.isFinite } : nil)
            return LegendItem(color: line.color, label: line.label, value: point.map { spec.format($0.average) } ?? "")
        }
    }

    /// The hovered time in Unix seconds, or `nil` when the pointer left the plot.
    private static func time(at phase: HoverPhase, proxy: ChartProxy, geometry: GeometryProxy) -> Int64? {
        guard case .active(let location) = phase, let plot = proxy.plotFrame else { return nil }
        let plotX = location.x - geometry[plot].origin.x
        return proxy.value(atX: plotX, as: Date.self).map { Int64($0.timeIntervalSince1970) }
    }
}

/// One plotted bucket: a band from `low` to `high` and the `average` line, already negated
/// for the lower half of a mirrored chart and clamped to the value axis.
struct HistoryMark: Identifiable {
    let series: String
    let color: Color
    let date: Date
    let low: Double
    let average: Double
    let high: Double

    var id: String { "\(series)@\(date.timeIntervalSince1970)" }

    /// Every bucket of `spec`, one Swift Charts series ("<key>#<n>") per continuous run.
    static func marks(
        spec: HistoryChartSpec, range: HistoryRange, points: [String: [HistoryPoint]],
        domain: ClosedRange<Double>
    ) -> [HistoryMark] {
        let downKey: String? = if case .mirrored(_, let down) = spec.layout { down.seriesKey } else { nil }
        let clamp = { (value: Double) in min(max(value, domain.lowerBound), domain.upperBound) }
        return spec.lines.flatMap { line in
            let sign: Double = line.seriesKey == downKey ? -1 : 1
            let finite = (points[line.seriesKey] ?? []).filter {
                $0.min.isFinite && $0.average.isFinite && $0.max.isFinite
            }
            let runs = HistorySegments.split(finite, gapThreshold: range.gapThreshold)
            return runs.enumerated().flatMap { index, run in
                run.map { point in
                    HistoryMark(
                        series: "\(line.seriesKey)#\(index)", color: line.color, date: point.date,
                        low: clamp(sign > 0 ? point.min : -point.max), average: clamp(sign * point.average),
                        high: clamp(sign > 0 ? point.max : -point.min))
                }
            }
        }
    }
}
