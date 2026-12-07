import Foundation

/// A history window and the storage tier that serves it.
public enum HistoryRange: Int, CaseIterable, Sendable, Identifiable {
    case hour = 0
    case day = 1
    case week = 2
    case month = 3

    /// The stored tier number.
    public var id: Int { rawValue }

    /// Seconds covered by one stored bucket.
    public var resolution: Int64 {
        switch self {
        case .hour: 2
        case .day: 60
        case .week: 300
        case .month: 1800
        }
    }

    /// Seconds of data kept in this tier.
    public var retention: Int64 {
        switch self {
        case .hour: 3600
        case .day: 86_400
        case .week: 604_800
        case .month: 2_592_000
        }
    }

    /// The largest spacing between neighbouring points that still counts as continuous.
    public var gapThreshold: Int64 { max(3 * resolution, 15) }

    /// The next finer tier, or nil for the finest.
    public var finer: HistoryRange? { HistoryRange(rawValue: rawValue - 1) }

    /// The range's user-visible name.
    public var title: LocalizedStringResource {
        switch self {
        case .hour: LocalizedStringResource("1 Hour", bundle: .atURL(Bundle.module.bundleURL))
        case .day: LocalizedStringResource("24 Hours", bundle: .atURL(Bundle.module.bundleURL))
        case .week: LocalizedStringResource("7 Days", bundle: .atURL(Bundle.module.bundleURL))
        case .month: LocalizedStringResource("30 Days", bundle: .atURL(Bundle.module.bundleURL))
        }
    }

    /// Floors `time` (Unix seconds) to the start of its bucket.
    public func bucketStart(_ time: Int64) -> Int64 {
        let (quotient, remainder) = time.quotientAndRemainder(dividingBy: resolution)
        return (remainder < 0 ? quotient - 1 : quotient) * resolution
    }
}
