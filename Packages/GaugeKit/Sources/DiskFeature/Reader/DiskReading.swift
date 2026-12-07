import GaugeCore
import SystemKit

/// Cumulative I/O counters of every drive, captured at one instant.
///
/// A snapshot on its own says nothing about rates; ``diskRates(from:to:)`` compares two.
public struct DiskActivitySnapshot: Sendable, Equatable {
    /// The counters of each block storage driver.
    public let drives: [BlockDriveCounters]
    /// When the snapshot was taken.
    public let timestamp: ContinuousClock.Instant

    /// Creates a snapshot.
    public init(drives: [BlockDriveCounters], timestamp: ContinuousClock.Instant) {
        self.drives = drives
        self.timestamp = timestamp
    }
}

/// What kind of storage a volume lives on, in the order the Volumes tile lists them.
public enum VolumeKind: Sendable, Equatable, CaseIterable {
    /// A built-in, non-removable drive.
    case `internal`
    /// A USB or Thunderbolt drive, or removable media such as an SD card.
    case external
    /// A mounted disk image.
    case diskImage
    /// A network share.
    case network
}

/// One mounted volume shown in the dropdown.
public struct Volume: Sendable, Equatable, Identifiable {
    /// The mount point, unique among mounted volumes.
    public let id: String
    /// The display name, such as "Macintosh HD".
    public let name: String
    /// What the volume lives on.
    public let kind: VolumeKind
    /// Whether this is the startup (root) volume.
    public let isStartup: Bool
    /// Total capacity in bytes.
    public let totalBytes: Int64
    /// Free bytes, counting purgeable space as Finder does.
    public let availableBytes: Int64

    /// Creates a volume.
    public init(id: String, name: String, kind: VolumeKind, isStartup: Bool, totalBytes: Int64, availableBytes: Int64) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isStartup = isStartup
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
    }

    /// Bytes in use, never negative.
    public var usedBytes: Int64 { max(totalBytes - availableBytes, 0) }

    /// How full the volume is, in 0...1; `nil` when its total is unknown (zero or less).
    public var usedFraction: Double? {
        guard totalBytes > 0 else { return nil }
        return min(Double(usedBytes) / Double(totalBytes), 1)
    }
}

/// Every listed volume, captured at one instant.
public struct VolumesSnapshot: Sendable, Equatable {
    /// The volumes, startup first (see ``VolumeList/sorted(_:)``).
    public let volumes: [Volume]
    /// When the snapshot was taken.
    public let timestamp: ContinuousClock.Instant

    /// Creates a snapshot.
    public init(volumes: [Volume], timestamp: ContinuousClock.Instant) {
        self.volumes = volumes
        self.timestamp = timestamp
    }
}

/// A source of disk activity and volume snapshots.
///
/// The model talks to this protocol rather than to `SystemKit` directly, so tests can
/// substitute a scripted reader. Implementations may block; callers run them off the main actor.
public protocol DiskReading: Sendable {
    /// Captures the cumulative I/O counters of every drive.
    func readActivity() throws -> DiskActivitySnapshot
    /// Captures the listed volumes and their capacity.
    func readVolumes() throws -> VolumesSnapshot
    /// Captures only the startup volume, for the menu bar while the dropdown is closed.
    func readStartupVolume() throws -> VolumesSnapshot
}

/// Reads live disk counters and volumes via `SystemKit`.
public struct SystemDiskReader: DiskReading {
    private static let logger = Log.logger(category: "disk")

    private let mounts: @Sendable () throws -> [MountedFileSystem]
    private let capacity: @Sendable (String) throws -> VolumeCapacity
    private let location: @Sendable (String) -> DiskLocation?
    private let drives: @Sendable () throws -> [BlockDriveCounters]

    /// Creates a reader of the real system.
    public init() {
        self.init(
            mounts: MountedFileSystems.all, capacity: VolumeCapacityReader.read(mountPoint:),
            location: BlockStorage.location(forBSDName:), drives: BlockStorage.driveCounters)
    }

    /// Creates a reader from replaceable system calls, for tests.
    init(
        mounts: @escaping @Sendable () throws -> [MountedFileSystem],
        capacity: @escaping @Sendable (String) throws -> VolumeCapacity,
        location: @escaping @Sendable (String) -> DiskLocation?,
        drives: @escaping @Sendable () throws -> [BlockDriveCounters]
    ) {
        self.mounts = mounts
        self.capacity = capacity
        self.location = location
        self.drives = drives
    }

    /// Captures the counters of every block storage driver.
    public func readActivity() throws -> DiskActivitySnapshot {
        DiskActivitySnapshot(drives: try drives(), timestamp: .now)
    }

    /// Captures the listed volumes, startup first.
    ///
    /// A local volume whose capacity can't be read is left out, unless it is the startup
    /// volume, which fails the whole read. Network shares are never queried: their figures
    /// come from the mount table's cache, so a dead server can't block the read.
    public func readVolumes() throws -> VolumesSnapshot {
        let listed = try mounts().filter(VolumeList.isListed)
        let volumes = try listed.compactMap { fileSystem in
            fileSystem.isLocal ? try localVolume(fileSystem) : Self.networkVolume(fileSystem)
        }
        return VolumesSnapshot(volumes: VolumeList.sorted(volumes), timestamp: .now)
    }

    /// Captures the startup volume alone: one capacity read and one IOKit lookup.
    /// - Throws: `StorageError.capacityUnavailable` when there is no root mount, or the
    ///   capacity read's error.
    public func readStartupVolume() throws -> VolumesSnapshot {
        guard let root = try mounts().first(where: \.isRoot) else {
            throw StorageError.capacityUnavailable(mountPoint: "/", reason: "no root file system mounted")
        }
        let volumes = try localVolume(root).map { [$0] } ?? []
        return VolumesSnapshot(volumes: volumes, timestamp: .now)
    }

    private func localVolume(_ fileSystem: MountedFileSystem) throws -> Volume? {
        let values: VolumeCapacity
        do {
            values = try capacity(fileSystem.mountPoint)
        } catch {
            if fileSystem.isRoot { throw error }
            // The mount point is a path the system created; the error stays private.
            Self.logger.info(
                """
                Skipped volume at \(fileSystem.mountPoint, privacy: .public): \
                \(String(describing: error), privacy: .private)
                """
            )
            return nil
        }
        let diskLocation = VolumeList.bsdName(fromDevice: fileSystem.device).flatMap(location)
        let kind = VolumeList.kind(
            isLocal: true, location: diskLocation, isInternal: values.isInternal, isRemovable: values.isRemovable)
        return Volume(
            id: fileSystem.mountPoint, name: values.name, kind: kind, isStartup: fileSystem.isRoot,
            totalBytes: values.totalBytes, availableBytes: values.availableBytes)
    }

    private static func networkVolume(_ fileSystem: MountedFileSystem) -> Volume {
        let name = fileSystem.mountPoint.split(separator: "/").last.map(String.init) ?? fileSystem.mountPoint
        return Volume(
            id: fileSystem.mountPoint, name: name, kind: .network, isStartup: fileSystem.isRoot,
            totalBytes: Int64(clamping: fileSystem.totalBytes),
            availableBytes: Int64(clamping: fileSystem.availableBytes))
    }
}
