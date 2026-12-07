import Foundation
import SystemKit

/// The kernel's memory pressure level.
public enum MemoryPressure: Sendable, Equatable {
    /// Plenty of memory is available.
    case normal
    /// The system is compressing and swapping to keep up.
    case warning
    /// Memory is critically short; apps may be terminated.
    case critical

    /// Maps `kern.memorystatus_vm_pressure_level` (1, 2 or 4); `nil` for any other value.
    public init?(kernelLevel: Int32) {
        switch kernelLevel {
        case 1: self = .normal
        case 2: self = .warning
        case 4: self = .critical
        default: return nil
        }
    }
}

/// Memory counters captured at one instant.
public struct MemorySnapshot: Sendable, Equatable {
    /// VM page counts.
    public let statistics: VMStatistics
    /// Installed physical memory, in bytes.
    public let physicalBytes: UInt64
    /// Swap usage; `nil` when that sysctl failed.
    public let swap: SwapUsage?
    /// Memory pressure level; `nil` when that sysctl failed or returned an unknown level.
    public let pressure: MemoryPressure?
    /// Per-process footprints; empty when processes were not requested.
    public let processes: [ProcessMemoryFootprint]
    /// When the snapshot was taken.
    public let timestamp: ContinuousClock.Instant

    /// Creates a snapshot.
    public init(
        statistics: VMStatistics, physicalBytes: UInt64, swap: SwapUsage?, pressure: MemoryPressure?,
        processes: [ProcessMemoryFootprint], timestamp: ContinuousClock.Instant
    ) {
        self.statistics = statistics
        self.physicalBytes = physicalBytes
        self.swap = swap
        self.pressure = pressure
        self.processes = processes
        self.timestamp = timestamp
    }
}

/// A source of memory snapshots.
///
/// The model talks to this protocol rather than to `SystemKit` directly, so tests can
/// substitute a scripted reader. Implementations may block; callers run them off the main actor.
public protocol MemoryReading: Sendable {
    /// Captures the current counters, including per-process footprints when `includeProcesses` is true.
    func read(includeProcesses: Bool) throws -> MemorySnapshot
}

/// Reads live counters from the kernel via `SystemKit`.
public struct SystemMemoryReader: MemoryReading {
    /// Creates a reader.
    public init() {}

    /// Captures VM statistics, swap, pressure and, if requested, per-process footprints.
    ///
    /// Throws only when the VM statistics can't be read; swap and pressure are optional extras.
    public func read(includeProcesses: Bool) throws -> MemorySnapshot {
        let statistics = try HostMemory.statistics()
        let pressure = (try? HostMemory.pressureLevel()).flatMap(MemoryPressure.init(kernelLevel:))
        return MemorySnapshot(
            statistics: statistics, physicalBytes: ProcessInfo.processInfo.physicalMemory,
            swap: try? HostMemory.swapUsage(), pressure: pressure,
            processes: includeProcesses ? Processes.memoryFootprints() : [], timestamp: .now)
    }
}
