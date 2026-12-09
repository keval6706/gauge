import GaugeCore
import Testing

@testable import DiskFeature

@Suite @MainActor struct DiskSectionsTests {
    private let list = [
        startup(), volume("Backup", kind: .external), volume("Stick", kind: .external, removable: true),
        volume("Share", kind: .network),
    ]
    private let spare = [UnmountedVolume(id: "disk6s1", name: "Spare", sizeBytes: 10, fileSystemKind: "exfat")]

    @Test func splitsVolumesIntoSections() {
        let s = DiskSections(volumes: list, unmounted: spare, options: .standard)
        #expect(s.disks.map(\.name) == ["Macintosh HD", "Backup"])
        #expect(s.network.map(\.name) == ["Share"] && s.removable.map(\.name) == ["Stick"])
        // Not Mounted is off by default.
        #expect(s.notMounted.isEmpty)
    }

    @Test func optionsHideSections() {
        let options = DiskSections.Options(showsRemovable: false, showsNetwork: false, showsNotMounted: true)
        let s = DiskSections(volumes: list, unmounted: spare, options: options)
        #expect(s.network.isEmpty && s.removable.isEmpty && s.notMounted == spare)
    }

    @Test func driveLabelNamesItsVolumesOrFallsBackToTheBSDName() {
        let volumes = [
            volume("Macintosh HD", startup: true, driveID: 1), volume("Data", driveID: 1),
            volume("Backup", kind: .external, driveID: 2),
        ]
        let rates = DiskRates(readBytesPerSecond: 0, writeBytesPerSecond: 0)
        #expect(
            DiskSections.label(for: DriveRates(id: 1, bsdName: "disk0", rates: rates), volumes: volumes)
                == "Macintosh HD, Data")
        #expect(DiskSections.label(for: DriveRates(id: 9, bsdName: "disk4", rates: rates), volumes: volumes) == "disk4")
        #expect(DiskSections.label(for: DriveRates(id: 9, bsdName: nil, rates: rates), volumes: []) == "Disk")
    }

    @Test func unmountedSizeText() {
        #expect(DiskUnmountedTile.sizeText(spare[0]) == Formatters.bytes(10))
        let unknown = UnmountedVolume(id: "disk7s1", name: "X", sizeBytes: nil, fileSystemKind: "hfs")
        #expect(DiskUnmountedTile.sizeText(unknown) == "—")
    }
}
