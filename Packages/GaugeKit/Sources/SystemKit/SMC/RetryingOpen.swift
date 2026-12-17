/// Something opened on first use, such as an SMC connection, that is tried again later if
/// opening fails, instead of staying unavailable until the app relaunches.
///
/// After a failure the next try waits 10 seconds, then twice as long after each further
/// failure, up to 10 minutes.
public struct RetryingOpen<Value> {
    /// The first wait after a failure.
    public static var firstDelay: Duration { .seconds(10) }
    /// The longest wait between tries.
    public static var longestDelay: Duration { .seconds(600) }

    /// The opened value, or nil before it opens.
    public private(set) var value: Value?
    /// Whether an open has been tried.
    public private(set) var hasTried = false
    /// Failed tries since the last success.
    public private(set) var failures = 0
    /// Why the last ``get(now:open:)`` failed, or nil if it didn't try or succeeded.
    public private(set) var lastError: (any Error)?
    private var nextTry: ContinuousClock.Instant?

    /// Creates one not yet opened.
    public init() {}

    /// The value, opening it with `open` if it isn't open and a try is due. When this call
    /// tried and failed, ``lastError`` holds why and ``failures`` counts it, so a caller can
    /// log only the first.
    public mutating func get(now: ContinuousClock.Instant = .now, open: () throws -> Value) -> Value? {
        lastError = nil
        if let value { return value }
        if let nextTry, now < nextTry { return nil }
        hasTried = true
        do {
            let opened = try open()
            value = opened
            failures = 0
            nextTry = nil
            return opened
        } catch {
            failures += 1
            nextTry = now + Self.delay(afterFailures: failures)
            lastError = error
            return nil
        }
    }

    /// Whether the last ``get(now:open:)`` failed for the first time since a success.
    public var didFirstFail: Bool { lastError != nil && failures == 1 }

    /// How long to wait after `failures` failures in a row.
    static func delay(afterFailures failures: Int) -> Duration {
        let doublings = min(max(failures - 1, 0), 10)
        return min(firstDelay * (1 << doublings), longestDelay)
    }
}

extension RetryingOpen: Sendable where Value: Sendable {}
