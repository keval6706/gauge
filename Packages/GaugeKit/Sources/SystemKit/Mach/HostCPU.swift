// Hand-written over Mach calls: no maintained Swift library wraps per-core CPU ticks.
import Darwin

/// Cumulative scheduler ticks for one CPU core.
public struct CPUTicks: Sendable, Equatable {
    /// Cumulative user-mode ticks; a UInt32 counter that wraps at 2^32 (use `&-` for deltas).
    public var user: UInt32
    /// Cumulative kernel-mode ticks; a UInt32 counter that wraps at 2^32 (use `&-` for deltas).
    public var system: UInt32
    /// Cumulative idle ticks; a UInt32 counter that wraps at 2^32 (use `&-` for deltas).
    public var idle: UInt32
    /// Cumulative niced user-mode ticks; a UInt32 counter that wraps at 2^32 (use `&-` for deltas).
    public var nice: UInt32

    /// Creates a tick sample.
    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

/// Host-wide CPU statistics.
public enum HostCPU {
    /// The host port, looked up once: every `mach_host_self()` call adds a send right
    /// that would have to be deallocated, so calling it per tick would leak.
    private static let host = mach_host_self()

    /// Returns cumulative ticks for every logical core, via `host_processor_info`.
    public static func perCoreTicks() throws -> [CPUTicks] {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(
            host, PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else {
            throw SystemKitError.kernel(operation: "host_processor_info", code: result)
        }
        defer {
            let size = Int(infoCount) * MemoryLayout<integer_t>.stride
            vm_deallocate(
                mach_task_self_, vm_address_t(UInt(bitPattern: info)), vm_size_t(size))
        }
        let stride = Int(CPU_STATE_MAX)
        return (0..<Int(cpuCount)).map { core in
            let base = core * stride
            return CPUTicks(
                user: UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                system: UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                idle: UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                nice: UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }
    }
}
