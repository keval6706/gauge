import SystemKit

/// Memory use derived from VM statistics, following Activity Monitor's definitions.
public struct MemoryUsage: Sendable, Equatable {
    /// Installed physical memory.
    public let physicalBytes: UInt64
    /// App memory: anonymous pages minus purgeable ones.
    public let appBytes: UInt64
    /// Wired memory.
    public let wiredBytes: UInt64
    /// Memory occupied by the compressor.
    public let compressedBytes: UInt64
    /// Cached files: file-backed plus purgeable pages.
    public let cachedBytes: UInt64
    /// Memory used: App + Wired + Compressed.
    public let usedBytes: UInt64
    /// `usedBytes` as a fraction of physical memory, in 0...1.
    public let usedFraction: Double
    /// Wired + Compressed as a fraction of physical memory, in 0...1: the pressure graph's value.
    public let pressureFraction: Double

    /// Creates a usage value.
    public init(
        physicalBytes: UInt64, appBytes: UInt64, wiredBytes: UInt64, compressedBytes: UInt64, cachedBytes: UInt64,
        usedBytes: UInt64, usedFraction: Double, pressureFraction: Double
    ) {
        self.physicalBytes = physicalBytes
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.cachedBytes = cachedBytes
        self.usedBytes = usedBytes
        self.usedFraction = usedFraction
        self.pressureFraction = pressureFraction
    }
}

// MARK: - Pure calculations

/// Returns `part / whole` clamped to 0...1, or 0 when `whole` is 0 (never NaN).
private func clampedRatio(_ part: UInt64, _ whole: UInt64) -> Double {
    whole == 0 ? 0 : min(Double(part) / Double(whole), 1)
}

/// Computes memory use from page counts; every count is pages × page size.
func memoryUsage(from statistics: VMStatistics, physicalBytes: UInt64) -> MemoryUsage {
    let page = statistics.pageSize
    let internalPages = statistics.internalPages
    let appPages = internalPages > statistics.purgeablePages ? internalPages - statistics.purgeablePages : 0
    let app = appPages * page
    let wired = statistics.wiredPages * page
    let compressed = statistics.compressorPages * page
    let cached = (statistics.externalPages + statistics.purgeablePages) * page
    let used = app + wired + compressed
    return MemoryUsage(
        physicalBytes: physicalBytes, appBytes: app, wiredBytes: wired, compressedBytes: compressed,
        cachedBytes: cached, usedBytes: used, usedFraction: clampedRatio(used, physicalBytes),
        pressureFraction: clampedRatio(wired + compressed, physicalBytes))
}

/// The `limit` largest footprints, largest first; ties broken by pid so the order is stable.
func topProcesses(_ footprints: [ProcessMemoryFootprint], limit: Int) -> [ProcessMemoryFootprint] {
    guard limit > 0 else { return [] }
    let ranked = footprints.sorted { lhs, rhs in
        lhs.bytes != rhs.bytes ? lhs.bytes > rhs.bytes : lhs.pid < rhs.pid
    }
    return Array(ranked.prefix(limit))
}
