import GaugeCore
import GaugeUI
import SwiftUI

/// The Disk dropdown (spec §5.2): how full the startup volume is, a mirrored read/write
/// graph and every mounted volume.
struct DiskDetailView: View {
    let model: DiskModel

    var body: some View {
        let startup = model.displayedStartupVolume
        DropdownContainer {
            DropdownHeader(
                title: DiskMonitor.displayName, context: Self.context(for: startup),
                value: startup?.usedFraction.map { Formatters.percent($0) }, unit: nil,
                isLoading: model.volumesLoadState == .loading)
        } content: {
            DiskActivityTile(model: model)
            DiskVolumesTile(volumes: model.volumes, loadState: model.volumesLoadState)
        }
    }

    /// The header's context line, for example "Macintosh HD · 124 GB free"; `nil` without a startup volume.
    static func context(for startup: Volume?) -> String? {
        guard let startup else { return nil }
        let free = Formatters.bytes(startup.availableBytes)
        return String(localized: "\(startup.name) · \(free) free", bundle: .module)
    }
}
