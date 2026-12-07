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

    @Test func locationIsNilForAnUnknownBSDName() {
        #expect(BlockStorage.location(forBSDName: "gauge-no-such-disk") == nil)
    }
}
