import GaugeCore
import GaugeUI
import SwiftUI

/// The Disk dropdown (spec §5.2): how full the startup volume is, a mirrored read/write
/// graph and the volumes in sections: Disks, Network Disks, Removable and Not Mounted.
struct DiskDetailView: View {
    let model: DiskModel
    var activityMode: DiskActivityMode = .total
    var sectionOptions: DiskSections.Options = .standard

    var body: some View {
        let startup = model.displayedStartupVolume
        DropdownContainer {
            DropdownHeader(
                title: DiskMonitor.displayName, context: Self.context(for: startup),
                value: startup?.usedFraction.map { Formatters.percent($0) }, unit: nil,
                isLoading: model.startupLoadState == .loading)
        } content: {
            DiskActivityTile(model: model, mode: activityMode)
            let sections = DiskSections(
                volumes: model.volumes, unmounted: model.unmountedVolumes, options: sectionOptions)
            let loadState = model.volumesLoadState
            DiskVolumesTile(title: Self.resource("Disks"), volumes: sections.disks, loadState: loadState)
            if loadState != .loading {
                if !sections.network.isEmpty {
                    DiskVolumesTile(
                        title: Self.resource("Network Disks"), volumes: sections.network, loadState: loadState)
                }
                if !sections.removable.isEmpty {
                    DiskVolumesTile(
                        title: Self.resource("Removable"), volumes: sections.removable, loadState: loadState)
                }
                if !sections.notMounted.isEmpty {
                    DiskUnmountedTile(volumes: sections.notMounted)
                }
            }
        }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .diskFeature)
    }

    /// The header's context line, for example "Macintosh HD · 124 GB free"; `nil` without a startup volume.
    static func context(for startup: Volume?) -> String? {
        guard let startup else { return nil }
        let free = Formatters.bytes(startup.availableBytes)
        return String(localized: "\(startup.name) · \(free) free", bundle: .module)
    }
}
