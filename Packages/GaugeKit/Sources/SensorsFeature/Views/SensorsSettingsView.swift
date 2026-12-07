import GaugeUI
import SwiftUI

/// Sensors' rows in the Settings page's Dropdown group: which temperature groups and
/// whether the fans appear.
struct SensorsSettingsView: View {
    @Bindable var preferences: SensorsPreferences

    var body: some View {
        ForEach(SensorCategory.groupedCases, id: \.self) { category in
            Toggle(isOn: isShown(category)) {
                Text(category.displayName)
            }
        }
        Toggle(isOn: $preferences.showFans) {
            Text("Show fans", bundle: .module)
        }
    }

    /// On when `category` is not in ``SensorsPreferences/hiddenGroups``.
    private func isShown(_ category: SensorCategory) -> Binding<Bool> {
        Binding(
            get: { !preferences.hiddenGroups.contains(category) },
            set: { isOn in
                preferences.hiddenGroups =
                    isOn
                    ? preferences.hiddenGroups.subtracting([category]) : preferences.hiddenGroups.union([category])
            })
    }
}
