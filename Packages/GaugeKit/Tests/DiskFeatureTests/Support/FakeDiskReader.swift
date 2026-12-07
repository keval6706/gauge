import DiskFeature
import SystemKit
import os

/// The error a `FakeDiskReader` throws for a scripted failure or once a script runs out.
struct ReadFailure: Error {}

/// A reader that returns scripted activity and volume results in order, each script
/// failing once exhausted, and counts the reads.
///
/// Thread-safe without `@unchecked Sendable`: all mutable state sits behind locks.
final class FakeDiskReader: DiskReading {
    private let activityScript: OSAllocatedUnfairLock<[Result<DiskActivitySnapshot, any Error>]>
    private let volumesScript: OSAllocatedUnfairLock<[Result<VolumesSnapshot, any Error>]>
    private let counts = OSAllocatedUnfairLock(initialState: (activity: 0, volumes: 0))

    init(
        activity: [Result<DiskActivitySnapshot, any Error>] = [],
        volumes: [Result<VolumesSnapshot, any Error>] = []
    ) {
        activityScript = OSAllocatedUnfairLock(initialState: activity)
        volumesScript = OSAllocatedUnfairLock(initialState: volumes)
    }

    /// How many activity reads have been attempted.
    var activityReadCount: Int { counts.withLock { $0.activity } }
    /// How many volume reads have been attempted.
    var volumesReadCount: Int { counts.withLock { $0.volumes } }

    func readActivity() throws -> DiskActivitySnapshot {
        counts.withLock { $0.activity += 1 }
        let next = activityScript.withLock { $0.isEmpty ? nil : $0.removeFirst() }
        guard let next else { throw ReadFailure() }
        return try next.get()
    }

    func readVolumes() throws -> VolumesSnapshot {
        counts.withLock { $0.volumes += 1 }
        let next = volumesScript.withLock { $0.isEmpty ? nil : $0.removeFirst() }
        guard let next else { throw ReadFailure() }
        return try next.get()
    }
}

/// A fixed reference time, so timestamps differ by exactly the offsets given.
let origin = ContinuousClock.Instant.now

/// Counters for one drive.
func drive(_ id: UInt64, read: UInt64, written: UInt64, location: DiskLocation = .internal)
    -> BlockDriveCounters
{
    BlockDriveCounters(id: id, bytesRead: read, bytesWritten: written, location: location)
}

/// An activity snapshot taken `seconds` after a fixed origin.
func activity(_ drives: [BlockDriveCounters], at seconds: Int) -> DiskActivitySnapshot {
    activity(drives, at: .seconds(seconds))
}

/// An activity snapshot taken `offset` after a fixed origin.
func activity(_ drives: [BlockDriveCounters], at offset: Duration) -> DiskActivitySnapshot {
    DiskActivitySnapshot(drives: drives, timestamp: origin + offset)
}

/// A volume; `total` and `free` in bytes.
func volume(
    _ name: String, id: String? = nil, kind: VolumeKind = .internal, startup: Bool = false, total: Int64 = 1000,
    free: Int64 = 250
) -> Volume {
    Volume(
        id: id ?? "/Volumes/\(name)", name: name, kind: kind, isStartup: startup, totalBytes: total,
        availableBytes: free)
}

/// A volumes snapshot taken `seconds` after a fixed origin.
func volumes(_ list: [Volume], at seconds: Int) -> VolumesSnapshot {
    VolumesSnapshot(volumes: list, timestamp: origin + .seconds(seconds))
}

/// The startup volume, `usedFraction` full of 1000 bytes.
func startup(used usedFraction: Double = 0.75) -> Volume {
    volume("Macintosh HD", id: "/", startup: true, total: 1000, free: Int64(1000 * (1 - usedFraction)))
}

/// A settable clock for the model's `now`, starting at the fixed origin.
final class TestClock: Sendable {
    private let instant = OSAllocatedUnfairLock(initialState: origin)

    /// The current time.
    var now: ContinuousClock.Instant { instant.withLock { $0 } }

    /// Moves the clock forward by `duration`.
    func advance(by duration: Duration) {
        instant.withLock { $0 += duration }
    }
}
