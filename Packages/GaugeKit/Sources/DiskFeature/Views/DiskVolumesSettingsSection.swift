import GaugeUI
import SwiftUI

/// "Disks in the Menu Bar" on the Disk page: the startup volume and every other volume,
/// mounted or chosen, each with a switch that gives it a menu bar item of its own.
struct DiskVolumesSettingsSection: View {
    let model: DiskModel
    let choices: VolumeChoices

    var body: some View {
        Section {
            ForEach(VolumeChoiceRows.rows(volumes: model.volumes, choices: choices)) { row in
                Toggle(isOn: binding(row.id)) {
                    HStack(spacing: 8) {
                        SidebarIcon(
                            symbolName: row.id == VolumeChoiceRows.startupRowID ? "gauge.disk" : "gauge.disk.volume",
                            tint: .gray
                        )
                        .opacity(row.isMounted ? 1 : 0.6)
                        Text(verbatim: row.name)
                            .lineLimit(1)
                            .foregroundStyle(row.isMounted ? .primary : .secondary)
                        Spacer()
                        if !row.isMounted {
                            Text(LocalizedStringResource("Not Mounted", bundle: .diskFeature))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: {
            Text(LocalizedStringResource("Disks in the Menu Bar", bundle: .diskFeature))
        } footer: {
            Text(
                LocalizedStringResource(
                    "Turn a disk on to show how full it is in the menu bar.", bundle: .diskFeature)
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        // The feature may not be running: read the volume list when the page opens.
        .task { await model.refreshVolumeList() }
    }

    private func binding(_ id: String) -> Binding<Bool> {
        guard id != VolumeChoiceRows.startupRowID else {
            return Binding(get: { choices.showsStartup }, set: { choices.showsStartup = $0 })
        }
        return Binding(get: { choices.isChosen(id) }, set: { choices.setChosen($0, id) })
    }
}
