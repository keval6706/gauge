import Foundation

/// The recorder's view of time: the wall clock for timestamps and a monotonic clock for
/// telling a clock change from time passing (spec §5.6).
public struct HistoryClock: Sendable {
    /// The wall clock, Unix seconds UTC.
    public var now: @Sendable () -> Int64
    /// A monotonic instant that keeps counting through sleep.
    public var uptime: @Sendable () -> ContinuousClock.Instant

    /// A clock reading `now` and `uptime`.
    public init(
        now: @escaping @Sendable () -> Int64, uptime: @escaping @Sendable () -> ContinuousClock.Instant
    ) {
        self.now = now
        self.uptime = uptime
    }

    /// The system's wall clock and `ContinuousClock`.
    public static let system = HistoryClock(
        now: { Int64(Date().timeIntervalSince1970.rounded(.down)) }, uptime: { ContinuousClock.now })
}
