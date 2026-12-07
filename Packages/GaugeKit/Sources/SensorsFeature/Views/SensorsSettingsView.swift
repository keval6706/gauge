import GaugeUI
import SwiftUI

/// The Temperature page's rows in the Settings Dropdown group: which temperature groups
/// appear.
struct SensorsSettingsView: View {
    @Bindable var preferences: SensorsPreferences

    var body: some View {
        ForEach(SensorCategory.groupedCases, id: \.self) { category in
            Toggle(isOn: isShown(category)) {
                Text(category.displayName)
            }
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
