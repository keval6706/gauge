import Darwin

/// The kind of a CPU core on Apple Silicon.
public enum CoreKind: Sendable, Equatable {
    /// A high-performance core.
    case performance
    /// A power-efficient core.
    case efficiency
}

/// The chip's name and how its cores split into performance and efficiency groups.
public struct CPUTopology: Sendable, Equatable {
    /// Marketing name such as "Apple M4 Max"; "Apple Silicon" when it cannot be read.
    public let chipName: String
    /// Number of performance cores (all cores when the split is unknown).
    public let performanceCores: Int
    /// Number of efficiency cores (0 when the split is unknown).
    public let efficiencyCores: Int

    /// Creates a topology.
    public init(chipName: String, performanceCores: Int, efficiencyCores: Int) {
        self.chipName = chipName
        self.performanceCores = performanceCores
        self.efficiencyCores = efficiencyCores
    }

    /// Total number of logical cores.
    public var coreCount: Int { performanceCores + efficiencyCores }

    /// The kind of the core at `index` in the order `HostCPU.perCoreTicks()` returns.
    ///
    /// On Apple Silicon the kernel numbers efficiency cores first (indices
    /// `0..<efficiencyCores`) and performance cores after them.
    public func coreKind(atIndex index: Int) -> CoreKind {
        index < efficiencyCores ? .efficiency : .performance
    }

    /// Reads the topology of this Mac via `sysctlbyname`.
    public static func current() -> CPUTopology {
        parse(
            brand: sysctlString("machdep.cpu.brand_string"),
            perfLevel0: sysctlInt("hw.perflevel0.physicalcpu"),
            perfLevel1: sysctlInt("hw.perflevel1.physicalcpu"),
            logicalFallback: sysctlInt("hw.logicalcpu") ?? 1)
    }

    /// Builds a topology from raw sysctl values. Level 0 is the performance cluster and
    /// level 1 the efficiency cluster. A missing or zero level 0 means the split is
    /// unknown, so all `logicalFallback` cores count as performance cores.
    static func parse(
        brand: String?, perfLevel0: Int?, perfLevel1: Int?, logicalFallback: Int
    ) -> CPUTopology {
        let name = brand.flatMap { $0.isEmpty ? nil : $0 } ?? "Apple Silicon"
        guard let performance = perfLevel0, performance > 0 else {
            return CPUTopology(
                chipName: name, performanceCores: max(logicalFallback, 0), efficiencyCores: 0)
        }
        return CPUTopology(
            chipName: name, performanceCores: performance, efficiencyCores: max(perfLevel1 ?? 0, 0))
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}
