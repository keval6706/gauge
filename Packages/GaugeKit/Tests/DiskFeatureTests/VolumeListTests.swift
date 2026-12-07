import SystemKit
import Testing

@testable import DiskFeature

/// A mount-table entry with the given traits.
private func fs(
    _ mountPoint: String, type: String = "apfs", root: Bool = false, browsable: Bool = true, local: Bool = true
) -> MountedFileSystem {
    var flags: UInt32 = 0
    if local { flags |= 0x1000 }
    if root { flags |= 0x4000 }
    if !browsable { flags |= 0x100000 }
    return MountedFileSystem(
        mountPoint: mountPoint, device: "/dev/disk9", typeName: type, flags: flags, blockSize: 4096,
        totalBlocks: 1, availableBlocks: 1)
}

@Suite struct VolumeListTests {
    @Test func hiddenMountsAreNotListed() {
        #expect(!VolumeList.isListed(fs("/System/Volumes/Data", browsable: false)))
        #expect(!VolumeList.isListed(fs("/dev", type: "devfs")))
        #expect(!VolumeList.isListed(fs("/System/Volumes/Data/home", type: "autofs", browsable: false)))
        #expect(VolumeList.isListed(fs("/", root: true)) && VolumeList.isListed(fs("/Volumes/Backup")))
    }

    @Test func kindClassifiesEveryVolume() {
        #expect(VolumeList.kind(isLocal: false, location: nil, isInternal: nil, isRemovable: nil) == .network)
        #expect(VolumeList.kind(isLocal: true, location: .file, isInternal: false, isRemovable: true) == .diskImage)
        #expect(
            VolumeList.kind(isLocal: true, location: .external, isInternal: false, isRemovable: false) == .external)
        // An SD card sits in a built-in reader but is removable.
        #expect(VolumeList.kind(isLocal: true, location: .internal, isInternal: true, isRemovable: true) == .external)
        #expect(
            VolumeList.kind(isLocal: true, location: .internal, isInternal: true, isRemovable: false) == .internal)
        #expect(VolumeList.kind(isLocal: true, location: nil, isInternal: nil, isRemovable: nil) == .internal)
    }

    @Test func sortedPutsStartupFirstThenKindThenName() {
        let list = [
            volume("Share", kind: .network), volume("b", kind: .external),
            volume("Macintosh HD", id: "/", startup: true), volume("A", kind: .external),
            volume("Xcode", kind: .diskImage),
        ]
        #expect(VolumeList.sorted(list).map(\.name) == ["Macintosh HD", "A", "b", "Xcode", "Share"])
    }

    @Test func bsdNameStripsTheDevicePrefix() {
        #expect(VolumeList.bsdName(fromDevice: "/dev/disk3s1s1") == "disk3s1s1")
        #expect(VolumeList.bsdName(fromDevice: "//guest@nas/share") == nil)
    }

    @Test func usedFractionIsNilForAZeroTotal() throws {
        #expect(volume("Empty", total: 0, free: 0).usedFraction == nil)
        let disk = volume("Macintosh HD", total: 494_000_000_000, free: 124_000_000_000)
        #expect(disk.usedBytes == 370_000_000_000)
        #expect(abs(try #require(disk.usedFraction) - 0.749) < 0.001)
    }
}
