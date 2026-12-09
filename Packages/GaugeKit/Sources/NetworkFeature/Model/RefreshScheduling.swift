/// Work scheduled for later; cancel it to stop it from running.
@MainActor
protocol ScheduledWork {
    /// Stops the work from running, if it hasn't yet.
    func cancel()
}

/// A clock that runs work after a delay, on the main actor.
///
/// The app uses ``TaskRefreshScheduler``; tests use a fake whose time moves only when told,
/// so timers, backoff and debouncing are tested without sleeping.
@MainActor
protocol RefreshScheduling: AnyObject {
    /// The current time.
    var now: ContinuousClock.Instant { get }
    /// Runs `action` once `delay` has passed, unless cancelled first.
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledWork
}

/// ``RefreshScheduling`` with a sleeping task per piece of work.
@MainActor
final class TaskRefreshScheduler: RefreshScheduling {
    private struct TaskWork: ScheduledWork {
        let task: Task<Void, Never>
        func cancel() { task.cancel() }
    }

    var now: ContinuousClock.Instant { ContinuousClock.now }

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledWork {
        TaskWork(
            task: Task { @MainActor in
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                action()
            })
    }
}
