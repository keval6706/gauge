import SystemKit

/// CPU utilisation between two snapshots. All values are fractions in 0...1.
public struct CPULoad: Sendable, Equatable {
    /// Busy fraction across all cores combined.
    public let total: Double
    /// Busy fraction of each core, in core order.
    public let perCore: [Double]
    /// Fraction spent in user mode (including niced processes), across all cores.
    public let user: Double
    /// Fraction spent in the kernel, across all cores.
    public let system: Double

    /// Creates a load value.
    public init(total: Double, perCore: [Double], user: Double, system: Double) {
        self.total = total
        self.perCore = perCore
        self.user = user
        self.system = system
    }
}

/// How much CPU one process used between two snapshots.
public struct ProcessUsage: Sendable, Equatable, Identifiable {
    /// Process identifier.
    public let pid: Int32
    /// Process name.
    public let name: String
    /// Share of one core, so a process busy on two cores reads 2.0 (range 0...core count).
    public let fraction: Double
    /// The process identifier.
    public var id: Int32 { pid }

    /// Creates a usage record.
    public init(pid: Int32, name: String, fraction: Double) {
        self.pid = pid
        self.name = name
        self.fraction = fraction
    }
}

// MARK: - Pure calculations
//
// Everything below is a pure function of its inputs: no clocks, no kernel calls.
// That keeps the arithmetic (counter wrap, zero intervals, pid reuse) unit-testable.

/// Tick deltas for one core, computed with wrapping subtraction because the
/// kernel's 32-bit counters wrap after long uptimes.
private struct TickDelta {
    let user: UInt64
    let system: UInt64
    let idle: UInt64

    init(from old: CPUTicks, to new: CPUTicks) {
        user = UInt64(new.user &- old.user) + UInt64(new.nice &- old.nice)
        system = UInt64(new.system &- old.system)
        idle = UInt64(new.idle &- old.idle)
    }

    var busy: UInt64 { user + system }
    var all: UInt64 { busy + idle }
}

/// Returns `part / whole`, or 0 when `whole` is 0 (never NaN).
private func ratio(_ part: UInt64, _ whole: UInt64) -> Double {
    whole == 0 ? 0 : Double(part) / Double(whole)
}

/// Computes CPU load between two tick samples.
///
/// Only the first `min(from.count, later.count)` cores are compared. An interval with no
/// elapsed ticks yields zero load.
func cpuLoad(from: [CPUTicks], to later: [CPUTicks]) -> CPULoad {
    let deltas = zip(from, later).map { TickDelta(from: $0, to: $1) }
    let user = deltas.reduce(0) { $0 + $1.user }
    let system = deltas.reduce(0) { $0 + $1.system }
    let all = deltas.reduce(0) { $0 + $1.all }
    return CPULoad(
        total: ratio(user + system, all),
        perCore: deltas.map { ratio($0.busy, $0.all) },
        user: ratio(user, all),
        system: ratio(system, all))
}

/// Ranks processes by CPU use between two samples, busiest first.
///
/// A process is counted only if the same pid has the same name in both samples, which
/// drops processes that started or exited in between and pids reused by a new process.
/// A counter that went backwards is skipped. Returns `[]` when `elapsedNanos` is 0.
func topProcesses(
    from: [ProcessCPUTime], to later: [ProcessCPUTime], elapsedNanos: UInt64, limit: Int
) -> [ProcessUsage] {
    guard elapsedNanos > 0, limit > 0 else { return [] }
    let previous = Dictionary(from.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
    let usages = later.compactMap { current -> ProcessUsage? in
        guard let old = previous[current.pid], old.name == current.name,
            current.cpuTimeNanos >= old.cpuTimeNanos
        else { return nil }
        let used = current.cpuTimeNanos - old.cpuTimeNanos
        return ProcessUsage(pid: current.pid, name: current.name, fraction: ratio(used, elapsedNanos))
    }
    // Busiest first; ties broken by pid so the order is stable between samples.
    let ranked = usages.sorted { lhs, rhs in
        lhs.fraction != rhs.fraction ? lhs.fraction > rhs.fraction : lhs.pid < rhs.pid
    }
    return Array(ranked.prefix(limit))
}

/// Converts a duration to whole nanoseconds, clamping negative durations to 0
/// and durations beyond `UInt64` to `UInt64.max`.
func nanoseconds(in duration: Duration) -> UInt64 {
    let nanos = (duration / .nanoseconds(1)).rounded(.down)
    guard nanos > 0 else { return 0 }
    // `nanos` is a whole number here, so `exactly` only fails beyond UInt64's range.
    return UInt64(exactly: nanos) ?? .max
}

/// The load and busiest processes between two snapshots.
///
/// The model calls this rather than the two functions above so it does not have to
/// deal with the interval arithmetic itself.
func cpuUsage(from previous: CPUSnapshot, to current: CPUSnapshot, processLimit: Int)
    -> (load: CPULoad, processes: [ProcessUsage])
{
    let elapsed = nanoseconds(in: current.timestamp - previous.timestamp)
    return (
        cpuLoad(from: previous.cores, to: current.cores),
        topProcesses(from: previous.processes, to: current.processes, elapsedNanos: elapsed, limit: processLimit)
    )
}
