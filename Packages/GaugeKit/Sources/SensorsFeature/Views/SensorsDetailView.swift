import GaugeCore
import GaugeUI
import SwiftUI

/// The Temperature item's dropdown: a hottest-temperature history and temperatures grouped
/// by category (native-ui §5.2). The fans have their own dropdown, ``SensorsFansDetailView``.
struct SensorsDetailView: View {
    /// The tiles the dropdown can show, top to bottom.
    enum TileKind: String, Equatable {
        case history = "graph"
        case temperatures, apps
    }

    /// The header title, the Temperature item's name.
    static let title = resource("Temperature")

    /// The tiles, top to bottom, by default and with no apps.
    static let tiles: [TileKind] = [.history, .temperatures]

    /// The tiles to show, in the shown sections' `order`; the apps row only when `hasApps`.
    static func visibleTiles(hasApps: Bool, order: [String]) -> [TileKind] {
        order.compactMap(TileKind.init(rawValue:)).filter { $0 != .apps || hasApps }
    }

    let model: SensorsModel
    let preferences: SensorsPreferences
    /// Returns the unit the user chose. Called on every render, because the app builds the
    /// popover once per status item, so a °C/°F change shows with the next sample.
    let temperatureUnit: @Sendable () -> TemperatureUnit
    /// The user's section order, colours and apps row; nil for the defaults and no apps.
    let customization: DropdownCustomization?

    init(
        model: SensorsModel, preferences: SensorsPreferences,
        temperatureUnit: @escaping @Sendable () -> TemperatureUnit, customization: DropdownCustomization? = nil
    ) {
        self.model = model
        self.preferences = preferences
        self.temperatureUnit = temperatureUnit
        self.customization = customization
    }

    private var palette: DropdownPalette { customization?.palette ?? DropdownPalette() }

    /// Whether the Temperatures tile lists every sensor. Kept here, above the dropdown's
    /// layout, so it survives the dropdown switching to its scrolling layout.
    @State private var isShowingAllSensors = false

    private var hottest: Sensor? { model.displayedHottest }

    /// The header's value and unit symbol in the current unit; `nil` without a hottest sensor.
    var headerParts: (value: String, unit: String)? {
        let unit = temperatureUnit()
        return hottest.map { SensorFormat.temperatureParts(celsius: $0.celsius, unit: unit) }
    }

    /// Whether the header shows a spinner: only until the first data arrives.
    var isLoading: Bool { model.loadState == .loading }

    @Environment(\.isDropdownSummary) private var isSummary

    var body: some View {
        let unit = temperatureUnit()
        let parts = headerParts
        DropdownContainer {
            DropdownHeader(
                title: Self.title, context: Self.context(hottest: hottest), value: parts?.value,
                unit: parts?.unit, isLoading: isLoading)
        } content: {
            ForEach(
                DropdownSummary.tiles(
                    Self.visibleTiles(
                        hasApps: !(customization?.apps.isEmpty ?? true),
                        order: customization?.visibleSectionIDs ?? SensorsDropdown.sections.map(\.id)),
                    isSummary: isSummary),
                id: \.self
            ) { tile in
                switch tile {
                case .history:
                    historyTile(unit: unit)
                case .temperatures:
                    SensorsTemperaturesTile(
                        groups: sensorGroups(model.sensors, hidden: preferences.hiddenGroups), sensors: model.sensors,
                        unit: unit, loadState: model.loadState, isShowingAll: $isShowingAllSensors)
                case .apps:
                    DropdownAppsTile(bundleIDs: customization?.apps ?? [])
                }
            }
        }
        .environment(\.dropdownPalette, palette)
    }

    /// The header's context line, for example "Hottest: CPU Die 4"; `nil` without a sensor.
    static func context(hottest: Sensor?) -> String? {
        hottest.map { String(localized: "Hottest: \($0.label)", bundle: .module) }
    }

    /// The title of the list of every sensor, for example "Show all 23 sensors".
    static func showAllTitle(count: Int) -> String {
        String(localized: "Show all \(count) sensors", bundle: .module)
    }

    private func historyTile(unit: TemperatureUnit) -> some View {
        let series = ChartSeries(
            id: "hottest", color: palette.color(SensorsDropdown.temperature), label: Self.resource("Hottest"),
            values: model.history.elements)
        return Tile(title: nil) {
            HistoryChart(
                series: [series],
                range: SensorsMonitor.temperatureRange, stacked: false, label: Self.resource("Temperature history"),
                format: { [unit] in Formatters.temperature(celsius: $0, unit: unit) },
                isAvailable: model.loadState != .unavailable
            )
            .showsHistoryOnHover(of: SensorsMonitor.id)
            LegendRow(items: [legendItem])
        }
    }

    private var legendItem: LegendItem {
        LegendItem(
            color: palette.color(SensorsDropdown.temperature), label: Self.resource("Hottest"), value: legendValue)
    }

    /// The legend value in the current unit: empty while loading (the dot and label stay),
    /// "—" when unavailable or when no CPU, GPU or SoC sensor exists.
    var legendValue: String {
        if let hottest { return Formatters.temperature(celsius: hottest.celsius, unit: temperatureUnit()) }
        return model.loadState == .loading ? "" : "—"
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .sensorsFeature)
    }
}
