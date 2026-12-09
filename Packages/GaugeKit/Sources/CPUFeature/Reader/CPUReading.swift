import Foundation
import SystemKit

/// Cumulative CPU counters captured at one instant.
///
/// A snapshot on its own says nothing about load; the calculator compares two of them.
public struct CPUSnapshot: Sendable, Equatable {
    /// Cumulative scheduler ticks for every logical core.
    public let cores: [CPUTicks]
    /// Cumulative CPU time per process; empty when processes were not requested.
    public let processes: [ProcessCPUTime]
    /// When the snapshot was taken.
    public let timestamp: ContinuousClock.Instant
    /// The 1, 5 and 15 minute load averages; `nil` when they couldn't be read.
    public let loadAverage: LoadAverage?
    /// When the Mac last started; `nil` when it couldn't be read.
    public let bootTime: Date?

    /// Creates a snapshot.
    public init(
        cores: [CPUTicks], processes: [ProcessCPUTime], timestamp: ContinuousClock.Instant,
        loadAverage: LoadAverage? = nil, bootTime: Date? = nil
    ) {
        self.cores = cores
        self.processes = processes
        self.timestamp = timestamp
        self.loadAverage = loadAverage
        self.bootTime = bootTime
    }
}

/// A source of CPU snapshots.
///
/// The model talks to this protocol rather than to `SystemKit` directly, so tests can
/// substitute a scripted reader. Implementations may block; callers run them off the main actor.
public protocol CPUReading: Sendable {
    /// Captures the current counters, including per-process times when `includeProcesses` is true.
    func read(includeProcesses: Bool) throws -> CPUSnapshot
}

/// Reads live counters from the kernel via `SystemKit`.
public struct SystemCPUReader: CPUReading {
    /// Creates a reader.
    public init() {}

    /// Captures per-core ticks, the load averages, the boot time and, if requested,
    /// per-process CPU time.
    ///
    /// Enumerating processes costs noticeably more than reading core ticks, so the
    /// model only asks for them while the detail view is open. The load averages and boot
    /// time are two cheap calls; a failure leaves them `nil` rather than failing the read.
    public func read(includeProcesses: Bool) throws -> CPUSnapshot {
        let cores = try HostCPU.perCoreTicks()
        let processes = includeProcesses ? Processes.cpuTimes() : []
        return CPUSnapshot(
            cores: cores, processes: processes, timestamp: .now, loadAverage: try? SystemLoad.loadAverage(),
            bootTime: try? SystemLoad.bootTime())
    }
}
