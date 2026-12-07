import GaugeCore
import GaugeUI
import SwiftUI

/// The history tile: download above and upload mirrored below, scaled to the recent peak.
struct NetworkHistoryTile: View {
    let model: NetworkModel

    /// The tile's qualifier: the chart's scale, for example "Peak 1 MB/s".
    static func qualifier(peak: Double, locale: Locale = .autoupdatingCurrent) -> String {
        let rate = RateFormat.rate(peak, locale: locale)
        return String(localized: "Peak \(rate)", bundle: .module, locale: locale)
    }

    private var usage: NetworkUsage? { model.displayedUsage }
    private var loadState: LoadState { LoadState(status: model.status, hasData: usage != nil) }

    var body: some View {
        Tile(title: nil, qualifier: Self.qualifier(peak: model.chartPeak)) {
            MirroredChart(
                up: ChartSeries(
                    id: "download", color: GaugeColor.download, label: Self.resource("Download"),
                    values: model.downloadHistory.elements),
                down: ChartSeries(
                    id: "upload", color: GaugeColor.upload, label: Self.resource("Upload"),
                    values: model.uploadHistory.elements),
                peak: model.chartPeak, label: Self.resource("Network history"),
                format: { RateFormat.rate($0) }, isAvailable: usage != nil
            )
            .showsHistoryOnHover(of: NetworkMonitor.id)
            LegendRow(items: [
                LegendItem(color: GaugeColor.download, label: Self.resource("Download"), value: rate(usage?.download)),
                LegendItem(color: GaugeColor.upload, label: Self.resource("Upload"), value: rate(usage?.upload)),
            ])
        }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .networkFeature)
    }

    /// A legend value: empty while loading (the dot and label stay), "—" when unavailable.
    private func rate(_ value: Double?) -> String {
        if let value { return RateFormat.rate(value) }
        return loadState == .loading ? "" : "—"
    }
}
