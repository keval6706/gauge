/// Something that reports values to long-term history.
@MainActor
public protocol HistorySource: AnyObject {
    /// The feature whose series these values belong to.
    var historySourceID: FeatureID { get }
    /// Fresh values since the last call; [] when not running, stale or unavailable.
    func historyValues() -> [HistoryValue]
}

/// Lets a source report each sample once, even when it is asked more often than it samples.
public struct HistoryFreshness: Sendable {
    private var last: Int?

    /// Creates a tracker that has seen no stamp yet.
    public init() {}

    /// True the first time `stamp` is seen, false until a different stamp arrives.
    public mutating func isFresh(_ stamp: Int) -> Bool {
        guard stamp != last else { return false }
        last = stamp
        return true
    }
}
