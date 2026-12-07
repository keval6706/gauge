import GaugeUI
import SwiftUI

/// Memory's rows in the Settings page's Dropdown group: how many top processes to list.
struct MemorySettingsView: View {
    @Bindable var preferences: MemoryPreferences

    var body: some View {
        SettingsPicker(selection: $preferences.topProcessCount) {
            ForEach(MemoryPreferences.topProcessCountChoices, id: \.self) { count in
                choiceLabel(count).tag(count)
            }
        } label: {
            Text("Top processes", bundle: .module)
        }
    }

    private func choiceLabel(_ count: Int) -> Text {
        count == 0 ? Text("None", bundle: .module) : Text(count, format: .number)
    }
}
