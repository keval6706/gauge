import Foundation
import Testing

@testable import SystemKit

@Suite struct BlockStorageTests {
    @Test func byteCountsReadsTheReadAndWriteKeys() {
        let stats: [String: Any] = [
            "Bytes (Read)": NSNumber(value: 165_478_400), "Bytes (Write)": NSNumber(value: 42),
            "Operations (Read)": 1417,
        ]
        #expect(BlockStorage.byteCounts(statistics: stats)! == (read: 165_478_400, written: 42))
    }

    @Test func byteCountsIsNilWhenAKeyIsMissing() {
        #expect(BlockStorage.byteCounts(statistics: ["Bytes (Read)": 1]) == nil)
    }

    @Test func locationParsesFileAsDiskImageOnly() {
        #expect(
            DiskLocation(protocolCharacteristics: [
                "Physical Interconnect": "Virtual Interface", "Physical Interconnect Location": "File",
            ]) == .file)
        // A VM's virtio boot disk may say "Virtual Interface" but is not a disk image.
        #expect(
            DiskLocation(protocolCharacteristics: [
                "Physical Interconnect": "Virtual Interface", "Physical Interconnect Location": "Internal",
            ]) == .internal)
        #expect(DiskLocation(protocolCharacteristics: ["Physical Interconnect Location": "External"]) == .external)
        #expect(DiskLocation(protocolCharacteristics: [:]) == .other(""))
        #expect(DiskLocation(protocolCharacteristics: ["Physical Interconnect Location": "Bay"]) == .other("Bay"))
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func driveCountersFindsAnInternalDrive() throws {
        #expect(try BlockStorage.driveCounters().contains { $0.location == .internal })
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func startupDiskIsInternal() throws {
        let root = try #require(try MountedFileSystems.all().first(where: \.isRoot))
        let name = String(root.device.dropFirst("/dev/".count))
        #expect(BlockStorage.location(forBSDName: name) == .internal)
    }

    /// A drive whose ID can't be read is skipped for that sample rather than given ID 0,
    /// which several drives could share and so produce a rate spike.
    @Test func driveIDIsNilWhenTheRegistryCallFails() {
        #expect(BlockStorage.entryID { _ in KERN_FAILURE } == nil)
        #expect(
            BlockStorage.entryID { id in
                id.pointee = 42
                return KERN_INVALID_ARGUMENT
            } == nil)
    }

    @Test func driveIDIsReadWhenTheRegistryCallSucceeds() {
        #expect(
            BlockStorage.entryID { id in
                id.pointee = 0x1_0000_02A5
                return KERN_SUCCESS
            } == 0x1_0000_02A5)
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func startupVolumeLeadsToACountedDrive() throws {
        let root = try #require(try MountedFileSystems.all().first(where: \.isRoot))
        let name = String(root.device.dropFirst("/dev/".count))
        let id = try #require(BlockStorage.driverID(forBSDName: name))
        let drive = try #require(try BlockStorage.driveCounters().first { $0.id == id })
        #expect(drive.bsdName?.hasPrefix("disk") == true)
    }

    @Test func driverIDIsNilForAnUnknownBSDName() {
        #expect(BlockStorage.driverID(forBSDName: "gauge-no-such-disk") == nil)
    }

    @Test func countersKeepTheirBSDName() {
        let counters = BlockDriveCounters(id: 1, bytesRead: 2, bytesWritten: 3, location: .internal, bsdName: "disk0")
        #expect(counters.bsdName == "disk0")
        #expect(BlockDriveCounters(id: 1, bytesRead: 2, bytesWritten: 3, location: .internal).bsdName == nil)
    }

    @Test func locationIsNilForAnUnknownBSDName() {
        #expect(BlockStorage.location(forBSDName: "gauge-no-such-disk") == nil)
    }
}
