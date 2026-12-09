import GaugeCore
import GaugeUI
import SwiftUI

/// The Pressure tile: a graph of (Wired + Compressed) ÷ physical memory, coloured by the
/// kernel's current pressure level, with the level named beside the title.
struct MemoryPressureTile: View {
    /// The latest usage; `nil` while loading or when unavailable.
    let usage: MemoryUsage?
    /// The kernel's pressure level; `nil` when unknown.
    let pressure: MemoryPressure?
    /// Recent pressure fractions, oldest first.
    let history: [Double]
    let loadState: LoadState
    @Environment(\.dropdownPalette) private var palette

    /// The whole series takes the current level's colour; the Pressure colour (green by
    /// default) while normal or unknown.
    private var color: Color {
        guard let pressure, pressure != .normal else { return palette.color(MemoryDropdown.pressure) }
        return pressure.color
    }

    var body: some View {
        Tile(title: resource("Pressure"), qualifier: pressure.map { String(localized: $0.title) } ?? "—") {
            HistoryChart(
                series: [ChartSeries(id: "pressure", color: color, label: resource("Pressure"), values: history)],
                range: 0...1, stacked: false, label: resource("Memory pressure history"),
                isAvailable: usage != nil
            )
            .showsHistoryOnHover(of: MemoryMonitor.id)
            LegendRow(items: [
                LegendItem(color: color, label: resource("Pressure"), value: percent(usage?.pressureFraction))
            ])
        }
    }

    private func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .memoryFeature)
    }

    /// A legend value: empty while loading (the dot and label stay), "—" when unavailable.
    private func percent(_ fraction: Double?) -> String {
        if let fraction { return Formatters.percent(fraction) }
        return loadState == .loading ? "" : "—"
    }
}
