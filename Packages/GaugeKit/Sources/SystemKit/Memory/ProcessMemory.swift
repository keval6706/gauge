// Hand-written over libproc calls: no maintained Swift library wraps per-process footprints.
import Darwin

/// The memory of one process: its physical footprint, as Activity Monitor's Memory column
/// shows, and its resident size, as its Real Memory column does.
public struct ProcessMemoryFootprint: Sendable, Equatable, Identifiable {
    /// Process identifier.
    public let pid: Int32
    /// Process name, falling back to the executable file name or "pid <n>".
    public let name: String
    /// Physical footprint (`ri_phys_footprint`), in bytes.
    public let bytes: UInt64
    /// Resident size (`ri_resident_size`), in bytes: "Real Memory".
    public let residentBytes: UInt64
    /// The process identifier.
    public var id: Int32 { pid }

    /// Creates a footprint record. The resident size defaults to 0.
    public init(pid: Int32, name: String, bytes: UInt64, residentBytes: UInt64 = 0) {
        self.pid = pid
        self.name = name
        self.bytes = bytes
        self.residentBytes = residentBytes
    }
}

extension Processes {
    /// Returns the physical footprint and resident size of every visible process (one
    /// `proc_pid_rusage` call each, no privileges needed for the user's own); skips pids that fail.
    public static func memoryFootprints() -> [ProcessMemoryFootprint] {
        allPIDs().compactMap { pid in
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { return nil }
            return ProcessMemoryFootprint(
                pid: pid, name: name(of: pid), bytes: usage.ri_phys_footprint, residentBytes: usage.ri_resident_size)
        }
    }
}
