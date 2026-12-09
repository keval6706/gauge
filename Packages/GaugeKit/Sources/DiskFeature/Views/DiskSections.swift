import Foundation

/// The dropdown's volume sections: Disks, Network Disks, Removable and Not Mounted, each
/// empty when it has nothing to show or the options hide it.
struct DiskSections: Equatable {
    /// Which optional sections the options show.
    struct Options: Equatable {
        var showsRemovable: Bool
        var showsNetwork: Bool
        var showsNotMounted: Bool

        /// The defaults: removable and network shown, not mounted hidden.
        static let standard = Options(showsRemovable: true, showsNetwork: true, showsNotMounted: false)
    }

    /// Internal and external local volumes, and disk images, startup first.
    let disks: [Volume]
    /// Network shares.
    let network: [Volume]
    /// Removable media.
    let removable: [Volume]
    /// Attached volumes that aren't mounted.
    let notMounted: [UnmountedVolume]

    /// Splits `volumes`, in their order, and `unmounted` by the `options`.
    init(volumes: [Volume], unmounted: [UnmountedVolume], options: Options) {
        disks = volumes.filter { VolumeList.section(of: $0) == .disks }
        network = options.showsNetwork ? volumes.filter { VolumeList.section(of: $0) == .network } : []
        removable = options.showsRemovable ? volumes.filter { VolumeList.section(of: $0) == .removable } : []
        notMounted = options.showsNotMounted ? unmounted : []
    }

    /// What the per-disk activity row calls `drive`: the names of the listed volumes on it,
    /// else its BSD name, else "Disk".
    static func label(for drive: DriveRates, volumes: [Volume]) -> String {
        let names = volumes.filter { $0.driveID == drive.id }.map(\.name)
        if !names.isEmpty { return names.formatted(.list(type: .and, width: .narrow)) }
        return drive.bsdName ?? String(localized: "Disk", bundle: .module)
    }
}
