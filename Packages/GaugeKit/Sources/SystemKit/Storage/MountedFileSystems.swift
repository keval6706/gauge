import Darwin
import Foundation

/// One entry of the kernel's mount table, as `getfsstat` reports it.
public struct MountedFileSystem: Sendable, Equatable {
    /// Where the file system is mounted, such as `"/"` or `"/Volumes/Backup"`.
    public let mountPoint: String
    /// What is mounted: a device such as `"/dev/disk3s1s1"`, or a server path for network shares.
    public let device: String
    /// The file system type, such as `"apfs"`, `"smbfs"` or `"devfs"`.
    public let typeName: String
    /// Whether it is stored locally (`MNT_LOCAL`); `false` for network shares.
    public let isLocal: Bool
    /// Whether it is the root file system (`MNT_ROOTFS`).
    public let isRoot: Bool
    /// Whether Finder shows it: `false` for hidden system mounts (`MNT_DONTBROWSE`).
    public let isBrowsable: Bool
    /// Total size in bytes, saturating at `UInt64.max`.
    public let totalBytes: UInt64
    /// Bytes available to unprivileged users, saturating at `UInt64.max`.
    public let availableBytes: UInt64

    /// Creates an entry from raw `statfs` fields.
    public init(
        mountPoint: String, device: String, typeName: String, flags: UInt32, blockSize: UInt32,
        totalBlocks: UInt64, availableBlocks: UInt64
    ) {
        self.mountPoint = mountPoint
        self.device = device
        self.typeName = typeName
        isLocal = flags & UInt32(MNT_LOCAL) != 0
        isRoot = flags & UInt32(MNT_ROOTFS) != 0
        isBrowsable = flags & UInt32(MNT_DONTBROWSE) == 0
        totalBytes = Self.bytes(blocks: totalBlocks, blockSize: blockSize)
        availableBytes = Self.bytes(blocks: availableBlocks, blockSize: blockSize)
    }

    private static func bytes(blocks: UInt64, blockSize: UInt32) -> UInt64 {
        let product = blocks.multipliedReportingOverflow(by: UInt64(blockSize))
        return product.overflow ? .max : product.partialValue
    }
}

/// Reads the kernel's mount table.
public enum MountedFileSystems {
    /// Spare entries allocated beyond the counted ones, in case a volume mounts in between.
    /// If even more mount in between, `getfsstat` fills only the buffer and the extras
    /// appear on the next call.
    private static let spareEntries = 4

    /// Every mounted file system.
    ///
    /// Uses `MNT_NOWAIT`, so figures for network shares come from the kernel's cache and a
    /// dead server can never block the call.
    /// - Throws: `StorageError.mountTable` when `getfsstat` fails.
    public static func all() throws -> [MountedFileSystem] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count >= 0 else { throw StorageError.mountTable(errno: errno) }
        let capacity = Int(count) + spareEntries
        let byteSize = Int32(clamping: capacity * MemoryLayout<statfs>.stride)
        let entries: [statfs] = try Array(unsafeUninitializedCapacity: capacity) { buffer, initialized in
            let filled = getfsstat(buffer.baseAddress, byteSize, MNT_NOWAIT)
            guard filled >= 0 else { throw StorageError.mountTable(errno: errno) }
            initialized = Int(filled)
        }
        return entries.map(entry)
    }

    private static func entry(_ raw: statfs) -> MountedFileSystem {
        MountedFileSystem(
            mountPoint: string(raw.f_mntonname), device: string(raw.f_mntfromname),
            typeName: string(raw.f_fstypename), flags: raw.f_flags, blockSize: raw.f_bsize,
            totalBlocks: raw.f_blocks, availableBlocks: raw.f_bavail)
    }

    /// Decodes a fixed-size, NUL-terminated C character array.
    private static func string<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(bytes: bytes, encoding: .utf8) ?? ""
        }
    }
}
