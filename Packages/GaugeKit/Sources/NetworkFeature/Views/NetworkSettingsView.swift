import GaugeUI
import SwiftUI

/// Network's rows in the Settings page's Dropdown group: which adapters to list and
/// whether to reveal the Wi-Fi name.
struct NetworkSettingsView: View {
    @Bindable var preferences: NetworkPreferences

    /// The note under the Wi-Fi name switch, explaining the Location prompt.
    private static let wiFiNameFootnote = LocalizedStringResource(
        "macOS asks for Location permission to reveal the Wi-Fi name. Gauge never uses or stores your location.",
        bundle: .networkFeature)

    var body: some View {
        Toggle(isOn: $preferences.showInactiveAdapters) {
            Text("Show adapters that aren't connected", bundle: .module)
        }
        Toggle(isOn: $preferences.showWiFiName) {
            Text("Show Wi-Fi network name", bundle: .module)
            Text(Self.wiFiNameFootnote)
        }
    }
}
