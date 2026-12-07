import os

/// Logs a read that fails on every tick only when it starts failing and when it recovers,
/// so an optional value that is silently missing (such as swap usage) still leaves a trace
/// without flooding the log. Safe to share across threads.
public final class FailureTransitionLog: Sendable {
    private let logger: Logger
    private let subject: String
    private let isFailing = OSAllocatedUnfairLock(initialState: false)

    /// Creates a log for `subject`, a short name for what is read, such as "Swap usage",
    /// written under `category` (see ``Log/logger(category:)``).
    public init(category: String, subject: String) {
        self.logger = Log.logger(category: category)
        self.subject = subject
    }

    /// Runs `read`, returning its value, or `nil` after recording the error it threw.
    public func value<T>(_ read: () throws -> T) -> T? {
        do {
            let value = try read()
            recordSuccess()
            return value
        } catch {
            recordFailure(error)
            return nil
        }
    }

    /// Records a failure; logs it and returns `true` only if the read was not already failing.
    @discardableResult
    public func recordFailure(_ error: any Error) -> Bool {
        let started = isFailing.withLock { failing in
            defer { failing = true }
            return !failing
        }
        if started {
            logger.error(
                "\(self.subject, privacy: .public) unavailable: \(String(describing: error), privacy: .public)")
        }
        return started
    }

    /// Records a success; logs and returns `true` only if the read was failing until now.
    @discardableResult
    public func recordSuccess() -> Bool {
        let recovered = isFailing.withLock { failing in
            defer { failing = false }
            return failing
        }
        if recovered {
            logger.info("\(self.subject, privacy: .public) available again")
        }
        return recovered
    }
}
