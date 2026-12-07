import GaugeCore
import GaugeUI
import SwiftUI

/// Disk reads above the centre line and writes below it, with the live rates underneath.
struct DiskActivityTile: View {
    /// The smallest graph scale, so a near-idle disk doesn't fill the graph with noise.
    static let peakFloor: Double = 1_000_000

    let model: DiskModel

    var body: some View {
        let history = model.rateHistory.elements
        let rates = model.displayedRates
        Tile(title: nil) {
            MirroredChart(
                up: ChartSeries(
                    id: "read", color: GaugeColor.diskRead, label: Self.resource("Read"),
                    values: history.map(\.readBytesPerSecond)),
                down: ChartSeries(
                    id: "write", color: GaugeColor.diskWrite, label: Self.resource("Write"),
                    values: history.map(\.writeBytesPerSecond)),
                peak: Self.peak(history), label: Self.resource("Disk activity"),
                format: { Formatters.bytesPerSecond($0) }, isAvailable: rates != nil
            )
            .showsHistoryOnHover(of: DiskMonitor.id)
            LegendRow(items: [
                LegendItem(
                    color: GaugeColor.diskRead, label: Self.resource("Read"), value: rate(rates?.readBytesPerSecond)),
                LegendItem(
                    color: GaugeColor.diskWrite, label: Self.resource("Write"),
                    value: rate(rates?.writeBytesPerSecond)),
            ])
        }
    }

    /// The graph scale: the highest read or write rate in `history`, at least ``peakFloor``.
    static func peak(_ history: [DiskRates]) -> Double {
        history.reduce(peakFloor) { max($0, $1.readBytesPerSecond, $1.writeBytesPerSecond) }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .diskFeature)
    }

    /// A legend value: empty while loading (the dot and label stay), "—" when unavailable.
    private func rate(_ bytesPerSecond: Double?) -> String {
        if let bytesPerSecond { return Formatters.bytesPerSecond(bytesPerSecond) }
        return model.activityLoadState == .loading ? "" : "—"
    }
}
