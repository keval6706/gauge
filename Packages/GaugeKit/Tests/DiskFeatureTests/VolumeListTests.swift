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

    @Test func sectionsSplitNetworkRemovableAndTheRest() {
        #expect(VolumeList.section(of: volume("Mac", startup: true)) == .disks)
        #expect(VolumeList.section(of: volume("Backup", kind: .external)) == .disks)
        #expect(VolumeList.section(of: volume("Xcode", kind: .diskImage, removable: true)) == .disks)
        #expect(VolumeList.section(of: volume("Stick", kind: .external, removable: true)) == .removable)
        #expect(VolumeList.section(of: volume("Share", kind: .network)) == .network)
    }

    @Test func notMountedListsUserVolumesWithAFileSystem() {
        func disk(
            _ bsd: String, name: String?, kind: String? = "apfs", mounted: Bool = false, roles: [String] = [],
            mountable: Bool = true, network: Bool = false
        ) -> DiskDescription {
            DiskDescription(
                bsdName: bsd, volumeName: name, mountPoint: mounted ? "/Volumes/\(bsd)" : nil, volumeUUID: nil,
                fileSystemKind: kind, isInternal: true, isRemovable: false, isEjectable: false, isNetwork: network,
                isWhole: false, isMountable: mountable, sizeBytes: 5_000, apfsRoles: roles)
        }
        let disks = [
            disk("disk4s1", name: "Untitled", kind: "exfat"), disk("disk2s1", name: "Macintosh HD", roles: ["System"]),
            disk("disk3s1", name: "Recovery", roles: ["Recovery"]), disk("disk5s2", name: "Archive"),
            disk("disk6s1", name: "Mounted", mounted: true), disk("disk0", name: nil, kind: nil),
            disk("disk7s1", name: "Odd", mountable: false), disk("disk8s1", name: nil, kind: "hfs"),
        ]
        #expect(
            VolumeList.unmounted(disks) == [
                UnmountedVolume(id: "disk5s2", name: "Archive", sizeBytes: 5_000, fileSystemKind: "apfs"),
                UnmountedVolume(id: "disk8s1", name: "disk8s1", sizeBytes: 5_000, fileSystemKind: "hfs"),
                UnmountedVolume(id: "disk4s1", name: "Untitled", sizeBytes: 5_000, fileSystemKind: "exfat"),
            ])
    }

    @Test func purgeableSpaceCanBeLeftOutOfFreeSpace() {
        let disk = volume("Mac", total: 1000, free: 400, purgeable: 150)
        #expect(disk.countingPurgeable(true) == disk)
        #expect(disk.countingPurgeable(false).availableBytes == 250)
        #expect(disk.countingPurgeable(false).purgeableBytes == 0)
        #expect(volume("Odd", free: 10, purgeable: 50).countingPurgeable(false).availableBytes == 0)
    }
}
