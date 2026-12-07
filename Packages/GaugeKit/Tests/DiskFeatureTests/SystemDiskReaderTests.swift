import SystemKit
import Testing
import os

@testable import DiskFeature

private struct CapacityFailure: Error {}

/// Records every argument passed to the reader's closures.
private final class CallLog: Sendable {
    private let calls = OSAllocatedUnfairLock<[String]>(initialState: [])
    var all: [String] { calls.withLock { $0 } }
    func record(_ call: String) { calls.withLock { $0.append(call) } }
}

private let rootFS = MountedFileSystem(
    mountPoint: "/", device: "/dev/disk3s1s1", typeName: "apfs", flags: 0x1000 | 0x4000, blockSize: 4096,
    totalBlocks: 1000, availableBlocks: 250)
private let usbFS = MountedFileSystem(
    mountPoint: "/Volumes/USB", device: "/dev/disk5s1", typeName: "msdos", flags: 0x1000, blockSize: 4096,
    totalBlocks: 1000, availableBlocks: 250)
private let shareFS = MountedFileSystem(
    mountPoint: "/Volumes/Share", device: "//guest@nas/Share", typeName: "smbfs", flags: 0, blockSize: 4096,
    totalBlocks: 1000, availableBlocks: 400)

private func capacity(_ name: String) -> VolumeCapacity {
    VolumeCapacity(name: name, totalBytes: 1000, availableBytes: 250, isInternal: true, isRemovable: false)
}

/// A reader whose capacity closure fails for the mount points in `failing`.
private func reader(
    mounts: [MountedFileSystem], failing: Set<String> = [], log: CallLog = CallLog()
) -> SystemDiskReader {
    SystemDiskReader(
        mounts: { mounts },
        capacity: { mountPoint in
            log.record("capacity \(mountPoint)")
            guard !failing.contains(mountPoint) else { throw CapacityFailure() }
            return capacity(mountPoint == "/" ? "Macintosh HD" : "USB")
        },
        location: { name in
            log.record("location \(name)")
            return .internal
        },
        drives: { [] })
}

@Suite struct SystemDiskReaderTests {
    @Test func readVolumesSkipsAVolumeThatFailsButKeepsTheRest() throws {
        let result = try reader(mounts: [rootFS, usbFS], failing: ["/Volumes/USB"]).readVolumes()
        #expect(result.volumes.map(\.id) == ["/"])
    }

    @Test func rootCapacityFailureFailsTheRead() {
        #expect(throws: CapacityFailure.self) {
            try reader(mounts: [rootFS, usbFS], failing: ["/"]).readVolumes()
        }
    }

    @Test func networkVolumeNeverQueriesCapacityOrIOKit() throws {
        let log = CallLog()
        let result = try reader(mounts: [rootFS, shareFS], log: log).readVolumes()
        #expect(log.all == ["capacity /", "location disk3s1s1"])
        let share = try #require(result.volumes.first { $0.id == "/Volumes/Share" })
        #expect(share.kind == .network && share.name == "Share" && !share.isStartup)
        #expect(share.totalBytes == 4_096_000 && share.availableBytes == 1_638_400)
        let root = try #require(result.volumes.first)
        #expect(root.isStartup && root.name == "Macintosh HD" && root.kind == .internal)
    }

    @Test func readStartupVolumeQueriesOnlyTheRoot() throws {
        let log = CallLog()
        let result = try reader(mounts: [usbFS, rootFS, shareFS], log: log).readStartupVolume()
        #expect(log.all == ["capacity /", "location disk3s1s1"])
        #expect(result.volumes.map(\.id) == ["/"] && result.volumes.first?.isStartup == true)
    }

    @Test func readStartupVolumeFailsWithoutARootMount() {
        #expect(throws: StorageError.self) { try reader(mounts: [usbFS]).readStartupVolume() }
    }

    @Test func realReaderFindsOneStartupVolume() throws {  // untagged: works on CI VMs
        let v = try SystemDiskReader().readVolumes().volumes
        #expect(v.filter(\.isStartup).count == 1 && v.first?.isStartup == true)
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func realReaderReadsActivity() throws {
        #expect(try !SystemDiskReader().readActivity().drives.isEmpty)
    }
}
