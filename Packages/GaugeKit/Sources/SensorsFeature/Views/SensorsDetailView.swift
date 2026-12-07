import GaugeCore
import GaugeUI
import SwiftUI

/// The Sensors dropdown, shared by the Temperature and Fans items: a hottest-temperature
/// history, temperatures grouped by category, and the fans (native-ui §5.2).
struct SensorsDetailView: View {
    /// The tiles the dropdown can show, top to bottom.
    enum TileKind: Equatable {
        case history, temperatures, fans
    }

    let model: SensorsModel
    let preferences: SensorsPreferences
    /// The unit the user chose for temperatures.
    let unit: TemperatureUnit

    init(model: SensorsModel, preferences: SensorsPreferences, unit: TemperatureUnit) {
        self.model = model
        self.preferences = preferences
        self.unit = unit
    }

    private var hottest: Sensor? { model.displayedHottest }

    var body: some View {
        let parts = hottest.map { SensorFormat.temperatureParts(celsius: $0.celsius, unit: unit) }
        DropdownContainer {
            DropdownHeader(
                title: SensorsMonitor.displayName, context: Self.context(hottest: hottest), value: parts?.value,
                unit: parts?.unit, isLoading: model.loadState == .loading)
        } content: {
            ForEach(Self.visibleTiles(fanCount: model.fans.count, showFans: preferences.showFans), id: \.self) { tile in
                switch tile {
                case .history:
                    historyTile
                case .temperatures:
                    SensorsTemperaturesTile(
                        groups: sensorGroups(model.sensors, hidden: preferences.hiddenGroups), sensors: model.sensors,
                        unit: unit, loadState: model.loadState)
                case .fans:
                    SensorsFansTile(fans: model.fans, loadState: model.loadState)
                }
            }
        }
    }

    /// The tiles to show: the graph and temperatures always, the fans when the Mac has
    /// fans and `showFans` is on.
    static func visibleTiles(fanCount: Int, showFans: Bool) -> [TileKind] {
        [.history, .temperatures] + (fanCount > 0 && showFans ? [.fans] : [])
    }

    /// The header's context line, for example "Hottest: CPU Die 4"; `nil` without a sensor.
    static func context(hottest: Sensor?) -> String? {
        hottest.map { String(localized: "Hottest: \($0.label)", bundle: .module) }
    }

    /// The title of the list of every sensor, for example "Show all 23 sensors".
    static func showAllTitle(count: Int) -> String {
        String(localized: "Show all \(count) sensors", bundle: .module)
    }

    private var historyTile: some View {
        let series = ChartSeries(
            id: "hottest", color: GaugeColor.temperature, label: Self.resource("Hottest"),
            values: model.history.elements)
        return Tile(title: nil) {
            HistoryChart(
                series: [series],
                range: SensorsMonitor.temperatureRange, stacked: false, label: Self.resource("Temperature history"),
                format: { [unit] in Formatters.temperature(celsius: $0, unit: unit) }, isAvailable: hottest != nil)
            LegendRow(items: [legendItem])
        }
    }

    private var legendItem: LegendItem {
        LegendItem(color: GaugeColor.temperature, label: Self.resource("Hottest"), value: legendValue)
    }

    /// The legend value: empty while loading (the dot and label stay), "—" when unavailable.
    private var legendValue: String {
        if let hottest { return Formatters.temperature(celsius: hottest.celsius, unit: unit) }
        return model.loadState == .loading ? "" : "—"
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .sensorsFeature)
    }
}
