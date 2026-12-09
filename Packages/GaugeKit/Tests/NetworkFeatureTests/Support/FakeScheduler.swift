@testable import NetworkFeature

/// A scheduler whose clock moves only when the test calls ``advance(by:)``, which runs the
/// work that has come due, in order.
@MainActor final class FakeScheduler: RefreshScheduling {
    private final class Work: ScheduledWork {
        let due: ContinuousClock.Instant
        let action: @MainActor () -> Void
        var isCancelled = false

        init(due: ContinuousClock.Instant, action: @escaping @MainActor () -> Void) {
            self.due = due
            self.action = action
        }

        func cancel() { isCancelled = true }
    }

    private(set) var now = ContinuousClock.now
    private var work: [Work] = []

    /// The delays still waiting to run, from now, soonest first.
    var pendingDelays: [Duration] {
        work.filter { !$0.isCancelled }.map { $0.due - now }.sorted()
    }

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledWork {
        let item = Work(due: now + delay, action: action)
        work.append(item)
        return item
    }

    /// Moves the clock on by `duration`, running everything that comes due.
    func advance(by duration: Duration) {
        let end = now + duration
        while let next = work.filter({ !$0.isCancelled && $0.due <= end }).min(by: { $0.due < $1.due }) {
            work.removeAll { $0 === next }
            now = next.due
            next.action()
        }
        work.removeAll(where: \.isCancelled)
        now = end
    }
}
