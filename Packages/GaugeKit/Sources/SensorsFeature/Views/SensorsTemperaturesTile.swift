import GaugeCore
import GaugeUI
import SwiftUI

/// The Temperatures tile: one average per category, then every sensor behind "Show all N sensors".
struct SensorsTemperaturesTile: View {
    /// The category averages to list, in display order.
    let groups: [SensorGroup]
    /// Every sensor, for the expandable list.
    let sensors: [Sensor]
    let unit: TemperatureUnit
    /// `.loading` shows a spinner; `.unavailable` shows "—" dimmed.
    let loadState: LoadState

    @State private var isShowingAll = false

    var body: some View {
        Tile(title: LocalizedStringResource("Temperatures", bundle: .sensorsFeature)) {
            switch loadState {
            case .loading:
                LoadingIndicator().frame(maxWidth: .infinity)
            case .unavailable:
                Text(verbatim: "—")
                    .accessibilityLabel(Text("No data", bundle: .module))
                    .dimmedWhenUnavailable(true)
            case .ready:
                ForEach(groups) { group in
                    groupRow(group)
                }
                DisclosureGroup(isExpanded: $isShowingAll) {
                    ForEach(sensors) { sensor in
                        ValueRow(
                            label: sensor.label, value: Formatters.temperature(celsius: sensor.celsius, unit: unit))
                    }
                } label: {
                    Text(verbatim: SensorsDetailView.showAllTitle(count: sensors.count))
                }
            }
        }
    }

    private func groupRow(_ group: SensorGroup) -> some View {
        HStack(spacing: 8) {
            Text(group.category.displayName)
            if group.count > 1 {
                Text("avg of \(group.count)", bundle: .module).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(verbatim: Formatters.temperature(celsius: group.averageCelsius, unit: unit))
                .monospacedDigit()
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
