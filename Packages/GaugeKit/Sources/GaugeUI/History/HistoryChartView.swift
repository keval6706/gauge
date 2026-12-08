import GaugeCore
import SwiftUI

/// One section of the history window: a headline title, the chart and its legend.
///
/// The plot depends only on the model, so hovering redraws just the hover layer and legend.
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
        HistoryPlot(model: model, now: now, hover: hover)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: HistoryAudioGraph.label(title: model.spec.title, range: model.range)))
            .accessibilityValue(accessibilityValue)
            .accessibilityChartDescriptor(
                HistoryAudioGraph(
                    title: model.spec.title, range: model.range, spec: model.spec, points: model.buckets))
    }

    private var accessibilityValue: Text {
        model.summary.isEmpty
            ? Text("No data", bundle: .module)
            : Text(verbatim: model.summary.formatted(.list(type: .and, width: .narrow)))
    }
}
