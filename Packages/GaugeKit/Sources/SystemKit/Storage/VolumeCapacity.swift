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

    /// Creates a capacity record.
    public init(name: String, totalBytes: Int64, availableBytes: Int64, isInternal: Bool?, isRemovable: Bool?) {
        self.name = name
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.isInternal = isInternal
        self.isRemovable = isRemovable
    }
}

/// Reads volume capacity through Foundation's URL resource values.
///
/// This can block on a slow or unresponsive file system: never call it for network shares.
public enum VolumeCapacityReader {
    private static let keys: Set<URLResourceKey> = [
        .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsRemovableKey,
    ]

    /// Reads the capacity of the volume mounted at `mountPoint`.
    /// - Throws: `StorageError.capacityUnavailable` when the values can't be read or the
    ///   total is missing.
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
        let free =
            available(
                important: values.volumeAvailableCapacityForImportantUsage, plain: values.volumeAvailableCapacity)
            ?? 0
        return VolumeCapacity(
            name: values.volumeLocalizedName ?? url.lastPathComponent, totalBytes: totalBytes,
            availableBytes: min(max(free, 0), totalBytes), isInternal: values.volumeIsInternal,
            isRemovable: values.volumeIsRemovable)
    }

    /// The free space to show: the "important usage" figure Finder uses (which counts
    /// purgeable space), falling back to the plain figure when it is missing or zero.
    public static func available(important: Int64?, plain: Int?) -> Int64? {
        if let important, important > 0 { return important }
        if let plain { return Int64(plain) }
        return important
    }
}
