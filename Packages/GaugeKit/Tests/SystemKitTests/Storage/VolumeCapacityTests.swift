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
        let error = #expect(throws: StorageError.self) {
            try VolumeCapacityReader.read(mountPoint: "/Volumes/gauge-missing")
        }
        guard case .capacityUnavailable(let mountPoint, let reason) = error else {
            Issue.record("unexpected error \(String(describing: error))")
            return
        }
        // The underlying Foundation error is kept, not replaced by a generic message.
        #expect(mountPoint == "/Volumes/gauge-missing")
        #expect(reason.contains("NSCocoaErrorDomain") || reason.contains("NSPOSIXErrorDomain"))
    }
}
