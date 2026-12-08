import GaugeCore
import GaugeUI
import SwiftUI

/// The Battery dropdown: charge, a charge history graph, the Health and Power tiles
/// (UI spec §5.2), and the connected Bluetooth devices, built from the shared GaugeUI
/// parts in the same structure as CPU's.
struct BatteryDetailView: View {
    let model: BatteryModel
    /// Connected Bluetooth devices; nil in previews without them.
    let deviceModel: DeviceBatteryModel?
    /// The user's temperature unit, read on every render so a change shows at once.
    let temperatureUnit: @MainActor () -> TemperatureUnit

    init(
        model: BatteryModel, devices: DeviceBatteryModel? = nil,
        temperatureUnit: @escaping @MainActor () -> TemperatureUnit
    ) {
        self.model = model
        self.deviceModel = devices
        self.temperatureUnit = temperatureUnit
    }

    private var snapshot: BatterySnapshot? { model.displayedSnapshot }
    /// Loading until the first read; unavailable only on a failed read.
    private var loadState: LoadState { LoadState(status: model.status, hasData: snapshot != nil) }

    var body: some View {
        DropdownContainer {
            DropdownHeader(
                title: BatteryMonitor.displayName,
                context: snapshot.map { BatteryText.context(state: $0.state, minutes: $0.minutesRemaining) },
                value: snapshot.map { Formatters.percent($0.charge) }, unit: nil,
                isLoading: loadState == .loading)
        } content: {
            historyTile
            BatteryHealthTile(snapshot: snapshot, loadState: loadState)
            BatteryPowerTile(snapshot: snapshot, loadState: loadState, temperatureUnit: temperatureUnit())
            if !devices.isEmpty {
                BatteryDevicesTile(devices: devices)
            }
        }
    }

    /// The connected devices the Devices tile lists; the tile is hidden when there are none.
    var devices: [DeviceBattery] { deviceModel?.connected ?? [] }

    /// Whether the graph draws in its live style: while loading too, so it doesn't look
    /// unavailable during the first second after launch.
    var isGraphAvailable: Bool { loadState != .unavailable }

    /// The legend's charge: empty while loading (the dot and label stay), "—" when unavailable.
    var legendValue: String {
        if let snapshot { return Formatters.percent(snapshot.charge) }
        return loadState == .loading ? "" : "—"
    }

    private var historyTile: some View {
        let chargeLabel = LocalizedStringResource("Charge", bundle: .batteryFeature)
        let charge = ChartSeries(
            id: "charge", color: GaugeColor.battery, label: chargeLabel, values: model.history.elements)
        return Tile(title: nil) {
            HistoryChart(
                series: [charge], range: 0...1, stacked: false,
                label: LocalizedStringResource("Battery charge history", bundle: .batteryFeature),
                isAvailable: isGraphAvailable
            )
            .showsHistoryOnHover(of: BatteryMonitor.id)
            LegendRow(items: [LegendItem(color: GaugeColor.battery, label: chargeLabel, value: legendValue)])
        }
    }
}
