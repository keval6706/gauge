import GaugeUI
import SwiftUI

/// Disk's rows in the Settings page's Options: how free space is counted, how activity is
/// shown and which sections the dropdown lists.
struct DiskSettingsView: View {
    @Bindable var preferences: DiskPreferences

    var body: some View {
        Toggle(isOn: $preferences.countsPurgeableAsFree) {
            Text("Count purgeable space as free", bundle: .module)
            Text(
                "Space macOS can clear when it's needed, such as caches, counts as free, as in Finder.", bundle: .module
            )
        }
        SettingsPicker(selection: $preferences.activityMode) {
            Text("Total", bundle: .module).tag(DiskActivityMode.total)
            Text("Per disk", bundle: .module).tag(DiskActivityMode.perDisk)
        } label: {
            Text("Activity", bundle: .module)
        }
        Toggle(isOn: $preferences.showsRemovable) {
            Text("Show removable disks", bundle: .module)
        }
        Toggle(isOn: $preferences.showsNetwork) {
            Text("Show network disks", bundle: .module)
        }
        Toggle(isOn: $preferences.showsNotMounted) {
            Text("Show disks not mounted", bundle: .module)
        }
    }
}
