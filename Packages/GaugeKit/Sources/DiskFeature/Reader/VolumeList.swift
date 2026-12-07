import Foundation
import SystemKit

/// Which mounts the Volumes tile lists, what kind each is, and in what order.
enum VolumeList {
    /// File system types that are never user volumes, even when browsable.
    private static let hiddenTypes: Set<String> = ["devfs", "autofs"]
    private static let devicePrefix = "/dev/"

    /// Whether to list a mount: the root volume always, otherwise only mounts Finder would
    /// show, which leaves out hidden system and simulator-runtime volumes.
    static func isListed(_ fileSystem: MountedFileSystem) -> Bool {
        fileSystem.isRoot || (fileSystem.isBrowsable && !hiddenTypes.contains(fileSystem.typeName))
    }

    /// Classifies a volume. A removable volume in a built-in reader (an SD card) counts as
    /// external; a local volume with nothing known about it counts as internal.
    static func kind(isLocal: Bool, location: DiskLocation?, isInternal: Bool?, isRemovable: Bool?) -> VolumeKind {
        guard isLocal else { return .network }
        switch location {
        case .file: return .diskImage
        case .external: return .external
        default: break
        }
        if isRemovable == true || isInternal == false { return .external }
        return .internal
    }

    /// `volumes` with the startup volume first, then by kind (internal, external, disk
    /// image, network), then by name as Finder sorts them.
    static func sorted(_ volumes: [Volume]) -> [Volume] {
        volumes.sorted { lhs, rhs in
            if lhs.isStartup != rhs.isStartup { return lhs.isStartup }
            let lhsRank = rank(lhs.kind)
            let rhsRank = rank(rhs.kind)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    /// The BSD disk name in a device path, such as `"disk3s1s1"` for `"/dev/disk3s1s1"`;
    /// `nil` for anything that isn't a `/dev/` device, such as a network share.
    static func bsdName(fromDevice device: String) -> String? {
        guard device.hasPrefix(devicePrefix), device.count > devicePrefix.count else { return nil }
        return String(device.dropFirst(devicePrefix.count))
    }

    private static func rank(_ kind: VolumeKind) -> Int {
        VolumeKind.allCases.firstIndex(of: kind) ?? VolumeKind.allCases.count
    }
}
