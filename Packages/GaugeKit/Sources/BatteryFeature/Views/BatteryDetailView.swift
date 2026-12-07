import GaugeCore
import GaugeUI
import SwiftUI

/// The Battery dropdown: charge, a charge history graph, and the Health and Power tiles
/// (UI spec §5.2), built from the shared GaugeUI parts in the same structure as CPU's.
struct BatteryDetailView: View {
    let model: BatteryModel
    /// The user's temperature unit, read on every render so a change shows at once.
    let temperatureUnit: @MainActor () -> TemperatureUnit

    init(model: BatteryModel, temperatureUnit: @escaping @MainActor () -> TemperatureUnit) {
        self.model = model
        self.temperatureUnit = temperatureUnit
    }

    private var snapshot: BatterySnapshot? { model.displayedSnapshot }
    /// Loading until the first read; unavailable only on a failed read.
    private var loadState: LoadState { LoadState(status: model.status, hasData: snapshot != nil) }

    var body: some View {
        DropdownContainer {
            DropdownHeader(
                title: LocalizedStringResource("Battery", bundle: .batteryFeature),
                context: snapshot.map { BatteryText.context(state: $0.state, minutes: $0.minutesRemaining) },
                value: snapshot.map { Formatters.percent($0.charge) }, unit: nil,
                isLoading: loadState == .loading)
        } content: {
            historyTile
            BatteryHealthTile(snapshot: snapshot, loadState: loadState)
            BatteryPowerTile(snapshot: snapshot, loadState: loadState, temperatureUnit: temperatureUnit())
        }
    }

    private var historyTile: some View {
        let charge = ChartSeries(
            id: "charge", color: GaugeColor.battery, label: LocalizedStringResource("Charge", bundle: .batteryFeature),
            values: model.history.elements)
        return Tile(title: nil) {
            HistoryChart(
                series: [charge], range: 0...1, stacked: false,
                label: LocalizedStringResource("Battery charge history", bundle: .batteryFeature),
                isAvailable: snapshot != nil)
        }
    }
}
