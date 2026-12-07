import Charts
import GaugeCore
import SwiftUI

/// One section of the history window: a headline title, the chart and its legend.
///
/// The marks depend only on the model, so hovering redraws just the overlay and legend.
struct HistoryChartView: View {
    let model: HistoryChartModel
    /// The right edge of the time axis: when the points were loaded.
    let now: Date
    @State private var hover: HistoryHoverTracker

    /// Creates a section; `hoverTime` pins the hover, for previews and rendering tests.
    init(model: HistoryChartModel, now: Date, hoverTime: Int64? = nil) {
        self.model = model
        self.now = now
        let tracker = HistoryHoverTracker()
        tracker.time = hoverTime
        _hover = State(initialValue: tracker)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.spec.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            chart
                .frame(minHeight: 100, maxHeight: .infinity)
            HistoryLegend(model: model, hover: hover)
        }
    }

    private var chart: some View {
        Chart {
            if model.showsZeroRule {
                RuleMark(y: .value(Text("Value", bundle: .module), 0))
                    .foregroundStyle(Color(nsColor: .separatorColor))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(model.marks) { mark in
                HistoryMarkContent(mark: mark)
            }
        }
        .chartXScale(domain: now.addingTimeInterval(-TimeInterval(model.range.retention))...now)
        .chartYScale(domain: model.domain)
        .chartLegend(.hidden)
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(verbatim: model.spec.format(model.isMirrored ? abs(number) : number))
                    }
                }
            }
        }
        .chartOverlay { proxy in
            HistoryHoverLayer(model: model, proxy: proxy, hover: hover)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: HistoryAudioGraph.label(title: model.spec.title, range: model.range)))
        .accessibilityValue(accessibilityValue)
        .accessibilityChartDescriptor(
            HistoryAudioGraph(title: model.spec.title, range: model.range, spec: model.spec, points: model.buckets))
    }

    private var accessibilityValue: Text {
        model.summary.isEmpty
            ? Text("No data", bundle: .module)
            : Text(verbatim: model.summary.formatted(.list(type: .and, width: .narrow)))
    }
}

/// One bucket's band and line, plus a point when it is alone in its run.
private struct HistoryMarkContent: ChartContent {
    let mark: HistoryMark

    var body: some ChartContent {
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
        if mark.isLone {
            PointMark(
                x: .value(Text("Time", bundle: .module), mark.date),
                y: .value(Text("Value", bundle: .module), mark.average)
            )
            .foregroundStyle(mark.color)
            .symbolSize(16)
        }
    }
}
