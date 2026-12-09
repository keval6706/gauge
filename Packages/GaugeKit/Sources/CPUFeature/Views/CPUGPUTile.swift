import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The GPU tile: the GPU's name and core count, its current utilisation with a bar, and
/// a history line.
struct CPUGPUTile: View {
    /// The latest statistics; `nil` shows "—" (or nothing while loading).
    let statistics: GPUStatistics?
    /// Recent utilisation fractions, oldest first.
    let history: [Double]
    let loadState: LoadState
    @Environment(\.dropdownPalette) private var palette

    /// The tile's context line, for example "Apple M4 Max · 32 cores"; either part alone
    /// when only one is known, `nil` when neither is.
    static func context(for statistics: GPUStatistics?) -> String? {
        let model = statistics?.model
        let cores = statistics?.coreCount
        switch (model, cores) {
        case (let model?, let cores?): return String(localized: "\(model) · \(cores) cores", bundle: .module)
        case (let model?, nil): return model
        case (nil, let cores?): return String(localized: "\(cores) cores", bundle: .module)
        case (nil, nil): return nil
        }
    }

    var body: some View {
        Tile(title: LocalizedStringResource("GPU", bundle: .cpuFeature)) {
            if let context = Self.context(for: statistics) {
                Text(verbatim: context)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            HStack(spacing: 8) {
                Text("Utilization", bundle: .module)
                Spacer(minLength: 8)
                Text(verbatim: valueText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            CapacityBar(fraction: statistics?.deviceUtilization, color: palette.color(CPUDropdown.gpu))
                .accessibilityHidden(true)
            HistoryChart(
                series: [series],
                range: 0...1, stacked: false,
                label: LocalizedStringResource("GPU history", bundle: .cpuFeature),
                isAvailable: statistics != nil)
        }
    }

    /// The history line.
    private var series: ChartSeries {
        ChartSeries(
            id: "gpu", color: palette.color(CPUDropdown.gpu),
            label: LocalizedStringResource("Utilization", bundle: .cpuFeature),
            values: history)
    }

    /// The current utilisation: empty while loading, "—" when unavailable.
    private var valueText: String {
        if let utilization = statistics?.deviceUtilization { return Formatters.percent(utilization) }
        return loadState == .loading ? "" : "—"
    }
}
