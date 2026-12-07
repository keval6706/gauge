import SwiftUI

/// CPU's own section in Settings: what the dropdown shows.
struct CPUSettingsView: View {
    @Bindable var preferences: CPUPreferences

    var body: some View {
        Section {
            Toggle(isOn: $preferences.showCores) {
                Text("Show cores", bundle: .module)
            }
            Picker(selection: $preferences.topProcessCount) {
                ForEach(CPUPreferences.topProcessCountChoices, id: \.self) { count in
                    choiceLabel(count).tag(count)
                }
            } label: {
                Text("Top processes", bundle: .module)
            }
        } header: {
            Text("Dropdown", bundle: .module)
        }
    }

    private func choiceLabel(_ count: Int) -> Text {
        count == 0 ? Text("None", bundle: .module) : Text(count, format: .number)
    }
}
