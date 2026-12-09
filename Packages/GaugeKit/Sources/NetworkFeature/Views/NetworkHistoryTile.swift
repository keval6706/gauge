import GaugeCore
import GaugeUI
import SwiftUI

/// The history tile: download above and upload mirrored below (Centred) or both from the
/// bottom with upload over download (Overlaid), scaled to the recent peak.
struct NetworkHistoryTile: View {
    let model: NetworkModel
    var options: RateFormatOptions = .standard
    var layout: TrafficGraphLayout = .centred
    @Environment(\.dropdownPalette) private var palette

    /// The tile's qualifier: the chart's scale, for example "Peak 1 MB/s".
    static func qualifier(
        peak: Double, options: RateFormatOptions = .standard, locale: Locale = .autoupdatingCurrent
    ) -> String {
        let rate = RateFormat.rate(peak, options: options, locale: locale)
        return String(localized: "Peak \(rate)", bundle: .module, locale: locale)
    }

    private var usage: NetworkUsage? { model.displayedUsage }
    private var loadState: LoadState { LoadState(status: model.status, hasData: usage != nil) }

    var body: some View {
        Tile(title: nil, qualifier: Self.qualifier(peak: model.chartPeak, options: options)) {
            chart.showsHistoryOnHover(of: NetworkMonitor.id)
            LegendRow(items: [
                LegendItem(
                    color: palette.color(NetworkDropdown.download), label: Self.resource("Download"),
                    value: rate(usage?.download)),
                LegendItem(
                    color: palette.color(NetworkDropdown.upload), label: Self.resource("Upload"),
                    value: rate(usage?.upload)),
            ])
        }
    }

    @ViewBuilder private var chart: some View {
        let download = ChartSeries(
            id: "download", color: palette.color(NetworkDropdown.download), label: Self.resource("Download"),
            values: model.downloadHistory.elements)
        let upload = ChartSeries(
            id: "upload", color: palette.color(NetworkDropdown.upload), label: Self.resource("Upload"),
            values: model.uploadHistory.elements)
        let options = options
        switch layout {
        case .centred:
            MirroredChart(
                up: download, down: upload, peak: model.chartPeak, label: Self.resource("Network history"),
                format: { RateFormat.rate($0, options: options) }, isAvailable: usage != nil)
        case .overlaid:
            HistoryChart(
                series: [download, upload], range: 0...model.chartPeak, stacked: false,
                label: Self.resource("Network history"), format: { RateFormat.rate($0, options: options) },
                isAvailable: usage != nil)
        }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .networkFeature)
    }

    /// A legend value: empty while loading (the dot and label stay), "—" when unavailable.
    private func rate(_ value: Double?) -> String {
        if let value { return RateFormat.rate(value, options: options) }
        return loadState == .loading ? "" : "—"
    }
}
