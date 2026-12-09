import GaugeCore
import GaugeUI
import SwiftUI

/// Disk reads above the centre line and writes below it, with the live rates underneath.
struct DiskActivityTile: View {
    /// The smallest graph scale, so a near-idle disk doesn't fill the graph with noise.
    static let peakFloor: Double = 1_000_000

    let model: DiskModel
    var mode: DiskActivityMode = .total
    @Environment(\.dropdownPalette) private var palette

    var body: some View {
        let history = model.rateHistory.elements
        let rates = model.displayedRates
        Tile(title: nil) {
            MirroredChart(
                up: ChartSeries(
                    id: "read", color: palette.color(DiskDropdown.read), label: Self.resource("Read"),
                    values: history.map(\.readBytesPerSecond)),
                down: ChartSeries(
                    id: "write", color: palette.color(DiskDropdown.write), label: Self.resource("Write"),
                    values: history.map(\.writeBytesPerSecond)),
                peak: Self.peak(history), label: Self.resource("Disk activity"),
                format: { Formatters.bytesPerSecond($0) }, isAvailable: rates != nil
            )
            .showsHistoryOnHover(of: DiskMonitor.id)
            legend(rates)
            if mode == .perDisk {
                perDiskRows
            }
        }
    }

    private func legend(_ rates: DiskRates?) -> some View {
        LegendRow(items: [
            LegendItem(
                color: palette.color(DiskDropdown.read), label: Self.resource("Read"),
                value: rate(rates?.readBytesPerSecond)),
            LegendItem(
                color: palette.color(DiskDropdown.write), label: Self.resource("Write"),
                value: rate(rates?.writeBytesPerSecond)),
        ])
    }

    /// One row per physical drive: its volumes' names, then its read and write rates.
    @ViewBuilder private var perDiskRows: some View {
        let volumes = model.volumes
        ForEach(model.activityStatus == .unavailable ? [] : model.driveRates) { drive in
            let label = DiskSections.label(for: drive, volumes: volumes)
            let read = Formatters.bytesPerSecond(drive.rates.readBytesPerSecond)
            let write = Formatters.bytesPerSecond(drive.rates.writeBytesPerSecond)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: label).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Self.rateText(read, color: palette.color(DiskDropdown.read))
                Self.rateText(write, color: palette.color(DiskDropdown.write))
            }
            .font(.callout)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(Self.spokenRates(read: read, write: write)))
        }
    }

    /// A rate after a small dot in its legend colour.
    private static func rateText(_ text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(verbatim: text).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
        }
    }

    /// What VoiceOver reads for a drive's rates, for example "Read 2 MB/s, write 1 MB/s".
    static func spokenRates(read: String, write: String) -> LocalizedStringResource {
        LocalizedStringResource("Read \(read), write \(write)", bundle: .diskFeature)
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
