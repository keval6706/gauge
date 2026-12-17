import Foundation

/// A mounted volume's name and capacity, as Finder reports them.
public struct VolumeCapacity: Sendable, Equatable {
    /// The volume's localized display name, such as "Macintosh HD".
    public let name: String
    /// Total capacity in bytes.
    public let totalBytes: Int64
    /// Free bytes, counting purgeable space as Finder does; within `0...totalBytes`.
    public let availableBytes: Int64
    /// Whether the volume is on an internal device, if known.
    public let isInternal: Bool?
    /// Whether the volume's media is removable, if known.
    public let isRemovable: Bool?
    /// Free bytes without purgeable space (the plain figure); within `0...availableBytes`.
    public let availableExcludingPurgeableBytes: Int64
    /// The volume's UUID, if the file system has one.
    public let uuid: String?

    /// Creates a capacity record. Without `availableExcludingPurgeableBytes`, no space is purgeable.
    public init(
        name: String, totalBytes: Int64, availableBytes: Int64, isInternal: Bool?, isRemovable: Bool?,
        availableExcludingPurgeableBytes: Int64? = nil, uuid: String? = nil
    ) {
        self.name = name
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.isInternal = isInternal
        self.isRemovable = isRemovable
        self.availableExcludingPurgeableBytes = availableExcludingPurgeableBytes ?? availableBytes
        self.uuid = uuid
    }
}

/// Reads volume capacity through Foundation's URL resource values.
///
/// This can block on a slow or unresponsive file system: never call it for network shares.
public enum VolumeCapacityReader {
    private static let keys: Set<URLResourceKey> = [
        .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsRemovableKey, .volumeUUIDStringKey,
    ]

    /// Reads the capacity of the volume mounted at `mountPoint`.
    /// - Throws: `StorageError.capacityUnavailable` when the values can't be read or the
    ///   total or free space is missing.
    public static func read(mountPoint: String) throws -> VolumeCapacity {
        let url = URL(fileURLWithPath: mountPoint, isDirectory: true)
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: keys)
        } catch {
            throw StorageError.capacityUnavailable(mountPoint: mountPoint, reason: String(describing: error))
        }
        guard let total = values.volumeTotalCapacity else {
            throw StorageError.capacityUnavailable(mountPoint: mountPoint, reason: "total capacity missing")
        }
        let totalBytes = Int64(total)
        // Unknown free space is an error, not "full": shown as 100% used, it could set off a warning.
        guard
            let free = available(
                important: values.volumeAvailableCapacityForImportantUsage, plain: values.volumeAvailableCapacity)
        else {
            throw StorageError.capacityUnavailable(mountPoint: mountPoint, reason: "free space missing")
        }
        let available = min(max(free, 0), totalBytes)
        return VolumeCapacity(
            name: values.volumeLocalizedName ?? url.lastPathComponent, totalBytes: totalBytes,
            availableBytes: available, isInternal: values.volumeIsInternal, isRemovable: values.volumeIsRemovable,
            availableExcludingPurgeableBytes: excludingPurgeable(
                plain: values.volumeAvailableCapacity.map(Int64.init), available: available),
            uuid: values.volumeUUIDString)
    }

    /// The free space without purgeable space: the plain figure, kept within
    /// `0...available`; `available` when the plain figure is missing.
    public static func excludingPurgeable(plain: Int64?, available: Int64) -> Int64 {
        guard let plain else { return available }
        return min(max(plain, 0), available)
    }

    /// The free space to show: the "important usage" figure Finder uses (which counts
    /// purgeable space), falling back to the plain figure when it is missing or zero.
    public static func available(important: Int64?, plain: Int?) -> Int64? {
        if let important, important > 0 { return important }
        if let plain { return Int64(plain) }
        return important
    }
}
