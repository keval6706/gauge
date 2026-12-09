import Foundation
import IOKit

/// Where a block storage device is attached, from its `"Physical Interconnect Location"`.
public enum DiskLocation: Sendable, Equatable {
    /// Built into the Mac, such as the internal SSD or SD card reader.
    case `internal`
    /// Attached from outside, such as a USB or Thunderbolt drive.
    case external
    /// Backed by a file: a mounted disk image.
    case file
    /// Any other location, with its raw value; `""` when the key is missing.
    case other(String)

    /// The `"Physical Interconnect Location"` key of a device's `"Protocol Characteristics"`.
    static let locationKey = "Physical Interconnect Location"

    /// Reads the location from a `"Protocol Characteristics"` dictionary.
    ///
    /// Only the location key counts: a VM's virtio boot disk reports a `"Virtual Interface"`
    /// interconnect yet sits at `"Internal"`, while disk images say `"File"`.
    public init(protocolCharacteristics: [String: Any]) {
        switch protocolCharacteristics[Self.locationKey] as? String ?? "" {
        case "Internal": self = .internal
        case "External": self = .external
        case "File": self = .file
        case let other: self = .other(other)
        }
    }
}

/// Cumulative I/O counters of one block storage driver.
public struct BlockDriveCounters: Sendable, Equatable {
    /// The driver's IORegistry entry ID, stable while the drive stays attached.
    public let id: UInt64
    /// Bytes read since the drive attached.
    public let bytesRead: UInt64
    /// Bytes written since the drive attached.
    public let bytesWritten: UInt64
    /// Where the drive is attached.
    public let location: DiskLocation
    /// The BSD name of the drive's whole disk, such as `"disk0"`, if it has one.
    public let bsdName: String?

    /// Creates a counter record.
    public init(id: UInt64, bytesRead: UInt64, bytesWritten: UInt64, location: DiskLocation, bsdName: String? = nil) {
        self.id = id
        self.bytesRead = bytesRead
        self.bytesWritten = bytesWritten
        self.location = location
        self.bsdName = bsdName
    }
}

/// Reads `IOBlockStorageDriver` statistics and device locations from the IORegistry.
public enum BlockStorage {
    private static let statisticsKey = "Statistics"
    private static let bytesReadKey = "Bytes (Read)"
    private static let bytesWrittenKey = "Bytes (Write)"
    private static let protocolCharacteristicsKey = "Protocol Characteristics"
    private static let bsdNameKey = "BSD Name"
    private static let driverClass = "IOBlockStorageDriver"

    /// The cumulative byte counters of every block storage driver.
    ///
    /// Drivers without a readable `"Statistics"` dictionary are skipped.
    /// - Throws: `SystemKitError.kernel` when the drivers cannot be enumerated.
    public static func driveCounters() throws -> [BlockDriveCounters] {
        var iterator: io_iterator_t = IO_OBJECT_NULL
        let result = IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching(driverClass), &iterator)
        guard result == KERN_SUCCESS else {
            throw SystemKitError.kernel(operation: "IOServiceGetMatchingServices", code: result)
        }
        defer { IOObjectRelease(iterator) }
        var drives: [BlockDriveCounters] = []
        while case let entry = IOIteratorNext(iterator), entry != IO_OBJECT_NULL {
            defer { IOObjectRelease(entry) }
            if let record = record(of: entry) {
                drives.append(record)
            }
        }
        return drives
    }

    /// Where the device holding the BSD disk `name` (such as `"disk3s1s1"`) is attached,
    /// or `nil` when no such disk exists.
    public static func location(forBSDName name: String) -> DiskLocation? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, name))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        return location(of: service)
    }

    /// The registry entry ID of the block storage driver that holds the BSD disk `name`
    /// (such as `"disk3s1s1"`), matching ``BlockDriveCounters/id``, or `nil` when there is
    /// no such disk or no driver above it. An APFS volume leads, through its container, to
    /// the physical drive's driver.
    public static func driverID(forBSDName name: String) -> UInt64? {
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, name))
        while entry != IO_OBJECT_NULL {
            if IOObjectConformsTo(entry, driverClass) != 0 {
                defer { IOObjectRelease(entry) }
                return entryID { IORegistryEntryGetRegistryEntryID(entry, $0) }
            }
            var parent: io_registry_entry_t = IO_OBJECT_NULL
            let result = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            entry = result == KERN_SUCCESS ? parent : IO_OBJECT_NULL
        }
        return nil
    }

    /// The read and written byte totals in a driver's `"Statistics"` dictionary, or `nil`
    /// when either is missing.
    public static func byteCounts(statistics: [String: Any]) -> (read: UInt64, written: UInt64)? {
        guard let read = (statistics[bytesReadKey] as? NSNumber)?.uint64Value,
            let written = (statistics[bytesWrittenKey] as? NSNumber)?.uint64Value
        else { return nil }
        return (read, written)
    }

    /// The counters of one driver entry, or `nil` without statistics.
    private static func record(of entry: io_registry_entry_t) -> BlockDriveCounters? {
        let property = IORegistryEntryCreateCFProperty(entry, statisticsKey as CFString, kCFAllocatorDefault, 0)
        guard let statistics = property?.takeRetainedValue() as? [String: Any],
            let bytes = byteCounts(statistics: statistics)
        else { return nil }
        // Without its own ID the drive can't be matched between samples; skip it.
        guard let id = entryID({ IORegistryEntryGetRegistryEntryID(entry, $0) }) else { return nil }
        let options = IOOptionBits(kIORegistryIterateRecursively)
        let bsdName = IORegistryEntrySearchCFProperty(entry, kIOServicePlane, bsdNameKey as CFString, nil, options)
        return BlockDriveCounters(
            id: id, bytesRead: bytes.read, bytesWritten: bytes.written, location: location(of: entry),
            bsdName: bsdName as? String)
    }

    /// The registry entry ID that `read` writes, or `nil` when `read` fails, so a drive
    /// whose ID can't be read is skipped rather than given ID 0.
    static func entryID(_ read: (UnsafeMutablePointer<UInt64>) -> kern_return_t) -> UInt64? {
        var id: UInt64 = 0
        guard read(&id) == KERN_SUCCESS else { return nil }
        return id
    }

    /// The location found on `entry` or the nearest ancestor with `"Protocol Characteristics"`.
    private static func location(of entry: io_registry_entry_t) -> DiskLocation {
        let options = IOOptionBits(kIORegistryIterateParents | kIORegistryIterateRecursively)
        let property = IORegistryEntrySearchCFProperty(
            entry, kIOServicePlane, protocolCharacteristicsKey as CFString, kCFAllocatorDefault, options)
        return DiskLocation(protocolCharacteristics: property as? [String: Any] ?? [:])
    }
}
