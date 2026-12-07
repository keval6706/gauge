import HistoryKit
import os

/// A clock tests move by hand: the wall clock and the monotonic clock advance together unless
/// a test sets the wall clock on its own, as when the user changes the time.
final class ManualClock: Sendable {
    private struct State {
        var now: Int64
        var uptime: ContinuousClock.Instant
    }

    private let state: OSAllocatedUnfairLock<State>

    /// A clock reading `now` on the wall.
    init(now: Int64) {
        state = OSAllocatedUnfairLock(initialState: State(now: now, uptime: ContinuousClock.now))
    }

    /// The wall clock, Unix seconds.
    var now: Int64 { state.withLock { $0.now } }

    /// Moves the monotonic clock on by `seconds`; the wall clock moves the same amount, or to `wall`.
    func advance(by seconds: Int64, wall: Int64? = nil) {
        state.withLock { state in
            state.uptime = state.uptime.advanced(by: .seconds(seconds))
            state.now = wall ?? state.now + seconds
        }
    }

    /// The clock as the recorder sees it.
    var historyClock: HistoryClock {
        HistoryClock(
            now: { [state] in state.withLock { $0.now } },
            uptime: { [state] in state.withLock { $0.uptime } })
    }
}
