import GaugeCore

/// Turns consecutive read failures into a ``SampleStatus``, using the rule every model
/// follows: the first failure without a value to fall back on is `.unavailable`; with a
/// value it is `.stale` until ``failuresUntilUnavailable`` in a row.
struct FailureCounter {
    /// Consecutive failed reads after which data is reported as unavailable.
    static let failuresUntilUnavailable = 3

    private var consecutiveFailures = 0

    /// Records a successful read and returns `.ok`.
    mutating func success() -> SampleStatus {
        consecutiveFailures = 0
        return .ok
    }

    /// Records a failed read; `hasValue` says whether an earlier value is still there to show.
    mutating func failure(hasValue: Bool) -> SampleStatus {
        consecutiveFailures += 1
        return !hasValue || consecutiveFailures >= Self.failuresUntilUnavailable ? .unavailable : .stale
    }
}
