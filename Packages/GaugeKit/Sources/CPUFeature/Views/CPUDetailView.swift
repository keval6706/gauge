import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The CPU dropdown: total load, a user/system history graph, per-core load and the
/// busiest processes, built from the shared GaugeUI parts (spec §5.1, §5.2).
///
/// This is the reference dropdown: other features copy its structure.
struct CPUDetailView: View {
    let model: CPUModel
    let preferences: CPUPreferences
    /// How many menu items the app shows below the dropdown, including "Gauge Settings…".
    let menuItemCount: Int

    private var load: CPULoad? { model.displayedLoad }

    var body: some View {
        DropdownContainer(maxHeight: nil, menuItemCount: menuItemCount) {
            DropdownHeader(
                title: CPUMonitor.displayName, context: Self.context(for: model.topology),
                value: load.map { Formatters.percent($0.total) }, unit: nil)
        } content: {
            historyTile
            if preferences.showCores {
                CPUCoresTile(perCore: load?.perCore, topology: model.topology)
            }
            if preferences.topProcessCount > 0 {
                CPUProcessesTile(
                    processes: Array(model.topProcesses.prefix(preferences.topProcessCount)),
                    isAvailable: load != nil)
            }
        }
    }

    /// The header's context line, for example "Apple M4 Max · 14 cores".
    static func context(for topology: CPUTopology) -> String {
        String(localized: "\(topology.chipName) · \(topology.coreCount) cores", bundle: .module)
    }

    private var historyTile: some View {
        let history = model.loadHistory.elements
        return Tile(title: nil) {
            HistoryChart(
                series: [
                    ChartSeries(
                        id: "user", color: GaugeColor.userLoad, label: Self.resource("User"),
                        values: history.map(\.user)),
                    ChartSeries(
                        id: "system", color: GaugeColor.systemLoad, label: Self.resource("System"),
                        values: history.map(\.system)),
                ],
                range: 0...1, stacked: true, label: Self.resource("CPU history"), isAvailable: load != nil)
            LegendRow(items: [
                LegendItem(color: GaugeColor.systemLoad, label: Self.resource("System"), value: percent(load?.system)),
                LegendItem(color: GaugeColor.userLoad, label: Self.resource("User"), value: percent(load?.user)),
                LegendItem(
                    color: Color(nsColor: .tertiaryLabelColor), label: Self.resource("Idle"),
                    value: percent(load.map { 1 - $0.total })),
            ])
        }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .cpuFeature)
    }

    private func percent(_ fraction: Double?) -> String {
        fraction.map { Formatters.percent($0) } ?? "—"
    }
}
