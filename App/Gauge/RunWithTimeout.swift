/// Runs `operation` and waits for it for at most `timeout`. Returns whether it finished in time.
///
/// A task group can't do this: it waits for every child before returning, and an operation that
/// awaits work outside it (such as `HistoryRecorder.flush()`, whose store call runs in its own
/// task) doesn't stop when cancelled. Here the operation keeps running after the timeout; only
/// the wait ends.
@MainActor
func runWithTimeout(_ timeout: Duration, _ operation: @escaping @MainActor () async -> Void) async -> Bool {
    await withCheckedContinuation { continuation in
        let resumer = ResumeOnce(continuation)
        let timer = Task {
            guard (try? await Task.sleep(for: timeout)) != nil else { return }
            resumer.resume(returning: false)
        }
        Task {
            await operation()
            timer.cancel()
            resumer.resume(returning: true)
        }
    }
}

/// Resumes a continuation the first time it is asked and ignores later calls.
@MainActor
private final class ResumeOnce {
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func resume(returning value: Bool) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
