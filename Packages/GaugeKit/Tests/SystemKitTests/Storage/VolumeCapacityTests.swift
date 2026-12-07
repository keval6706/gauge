import Testing

@testable import SystemKit

@Suite struct VolumeCapacityTests {
    @Test func availableUsesImportantUsageThenFallsBack() {
        #expect(VolumeCapacityReader.available(important: 100, plain: 7) == 100)
        #expect(VolumeCapacityReader.available(important: nil, plain: 7) == 7)
        #expect(VolumeCapacityReader.available(important: 0, plain: 7) == 7)
        #expect(VolumeCapacityReader.available(important: nil, plain: nil) == nil)
    }

    @Test func readsTheStartupVolume() throws {
        let c = try VolumeCapacityReader.read(mountPoint: "/")
        #expect(!c.name.isEmpty && c.totalBytes > 0 && (0...c.totalBytes).contains(c.availableBytes))
    }

    @Test func missingMountPointThrows() {
        #expect(throws: StorageError.capacityUnavailable(mountPoint: "/Volumes/gauge-missing")) {
            try VolumeCapacityReader.read(mountPoint: "/Volumes/gauge-missing")
        }
    }
}
