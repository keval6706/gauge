import GaugeCore
import os

/// Why history couldn't be loaded.
public enum HistoryLoadFailure: Error, Sendable {
    /// The user switched history off.
    case off
    /// The store couldn't be opened or read.
    case unavailable
}

/// Collects every source's values after each sampler tick, buffers them in 2-second buckets and
/// writes them to the store every 30 seconds (spec §5.3, §5.5 and §5.6).
///
/// Every store call is an `await`ed call on the store's actor, so the main actor never waits on
/// SQLite. Store calls run one at a time, in the order they were asked for.
@MainActor
public final class HistoryRecorder {
    /// Ticks between flushes: 30 s at the default 2 s interval.
    public static let flushEveryTicks = 15
    /// The most history kept in memory while writes fail.
    public static let maxBufferedSeconds: Int64 = 600
    /// Clock changes up to this many seconds (such as NTP slews) are ignored.
    public static let clockJumpTolerance: Int64 = 60

    private static let logger = Log.logger(category: "history")

    private let sources: [any HistorySource]
    private let store: (any HistoryStoring)?
    private let clock: HistoryClock

    /// Whether history is recorded. Off means nothing is recorded and the store is empty.
    public private(set) var isEnabled: Bool
    /// Whether a store exists; false when it couldn't be opened.
    public var isAvailable: Bool { store != nil }

    /// Buckets not written yet.
    private(set) var pending = PendingBuckets()
    private var ticksSinceFlush = 0
    private var previousTick: (wall: Int64, uptime: ContinuousClock.Instant)?
    /// The wall time of the last recorded tick; its bucket may still gain readings.
    private var lastTickTime: Int64?
    private var skipsNextTick = false
    /// True after a failed write until one succeeds; the buffer is capped on every tick meanwhile.
    private var isWriteFailing = false
    /// Bumped by `clear`, so a flush that started before it doesn't put its buckets back.
    private(set) var generation = 0
    private var loggedFailures: Set<String> = []
    private var subscription: SamplerSubscription?
    /// The last queued store operation; each new one waits for it.
    private var queueTail: Task<Void, Never>?

    /// A recorder for `sources`. `store` is nil when it couldn't be opened; create it off the
    /// main actor, since opening it touches the disk.
    public init(
        sources: [any HistorySource], store: (any HistoryStoring)?, clock: HistoryClock = .system,
        isEnabled: Bool
    ) {
        self.sources = sources
        self.store = store
        self.clock = clock
        self.isEnabled = isEnabled
    }

    // MARK: - Lifecycle

    /// Records after every tick of `sampler`, once its features have sampled. First purges rows
    /// written under a clock that has since moved back while Gauge wasn't running.
    public func start(sampler: Sampler) {
        subscription = sampler.subscribe(phase: .afterSample) { [weak self] in await self?.tick() }
        guard isEnabled, let store else { return }
        let now = clock.now()
        enqueue { await self.purgeIfWrittenInTheFuture(store, now: now) }
    }

    /// Stops recording. Buffered buckets stay until the next flush.
    public func stop() {
        subscription?.cancel()
        subscription = nil
        previousTick = nil
    }

    /// Flushes before the Mac sleeps.
    public func systemWillSleep() async {
        await flush()
    }

    /// Skips the next tick, whose rates would average over the whole sleep.
    public func systemDidWake() {
        skipsNextTick = true
    }

    /// Turns recording on or off. Off drops the buffer and deletes all history.
    public func setEnabled(_ isOn: Bool) async {
        guard isOn != isEnabled else { return }
        isEnabled = isOn
        previousTick = nil
        ticksSinceFlush = 0
        if !isOn { await clear() }
    }

    /// Drops the buffer and deletes all history. Wins over a flush already in flight.
    public func clear() async {
        generation += 1
        pending.removeAll()
        lastTickTime = nil
        ticksSinceFlush = 0
        guard let store else { return }
        await serially {
            do {
                try await store.clear()
            } catch {
                self.logOnce(error, "Couldn't clear history")
            }
        }
    }

    // MARK: - Recording

    /// Reads every source, folds the values into the open buckets and queues a flush every 15
    /// ticks. It never waits for the store, so a slow disk can't hold up the sampler.
    func tick() async {
        guard isEnabled, store != nil else { return }
        let now = clock.now()
        let uptime = clock.uptime()
        let movedBack = clockMovedBack(now: now, uptime: uptime)
        previousTick = (now, uptime)
        // Always ask, so a skipped tick's values aren't handed out again on the next one.
        let values = sources.flatMap { $0.historyValues() }
        if movedBack { purgeAfterClockMovedBack(to: now) }
        guard isEnabled else { return }
        if skipsNextTick {
            skipsNextTick = false
            return
        }
        pending.add(values, at: now)
        if isWriteFailing { pending.dropOlder(than: now - Self.maxBufferedSeconds) }
        lastTickTime = now
        ticksSinceFlush += 1
        if ticksSinceFlush >= Self.flushEveryTicks {
            ticksSinceFlush = 0
            enqueue { await self.performFlush() }
        }
    }

    /// Writes every buffered bucket, including the open bucket's partial contents.
    public func flush() async {
        await serially { await self.performFlush() }
    }

    private func performFlush() async {
        guard isEnabled, let store else { return }
        let now = clock.now()
        let generation = self.generation
        let buckets = pending.drain(through: now)
        let flushedThrough = flushedThrough(now: now)
        ticksSinceFlush = 0
        do {
            try await store.write(buckets, flushedThrough: flushedThrough, now: now)
            isWriteFailing = false
        } catch {
            // A clear while the write was in flight wins: its buckets are gone for good.
            guard generation == self.generation else { return }
            isWriteFailing = true
            pending.restore(buckets)
            // Trim against the clock as it is now: it may have moved back while the write was in
            // flight, making some restored buckets lie in the future.
            let current = clock.now()
            pending.dropNewer(than: current)
            pending.dropOlder(than: current - Self.maxBufferedSeconds)
            logOnce(error, "Couldn't write history; keeping up to 10 minutes in memory")
        }
    }

    /// The start of the last tick's bucket, which may still gain readings (or of `now`'s, if
    /// earlier). Everything older has just been drained into this write, and anything still
    /// pending starts after `now`. Coarser tiers roll up only before this, so a reading that lands
    /// in a bucket after it was written still reaches them.
    private func flushedThrough(now: Int64) -> Int64 {
        HistoryRange.hour.bucketStart(min(lastTickTime ?? now, now))
    }

    // MARK: - Reading

    /// Each key's points in `range`'s window, `[now - retention, now]`, after a flush.
    public func points(seriesKeys: [String], range: HistoryRange) async
        -> Result<[String: [HistoryPoint]], HistoryLoadFailure>
    {
        guard isEnabled else { return .failure(.off) }
        guard let store else { return .failure(.unavailable) }
        await flush()
        return await serially {
            guard self.isEnabled else { return .failure(.off) }
            let now = self.clock.now()
            do {
                let points = try await store.points(
                    seriesKeys: seriesKeys, range: range, from: now - range.retention, to: now)
                return .success(points)
            } catch {
                self.logOnce(error, "Couldn't read history")
                return .failure(.unavailable)
            }
        }
    }

    // MARK: - Clock changes

    /// True when the wall clock fell behind the monotonic clock by more than the tolerance.
    private func clockMovedBack(now: Int64, uptime: ContinuousClock.Instant) -> Bool {
        guard let previousTick else { return false }
        let wallDelta = now - previousTick.wall
        let uptimeDelta = (uptime - previousTick.uptime).components.seconds
        return uptimeDelta - wallDelta > Self.clockJumpTolerance
    }

    private func purgeAfterClockMovedBack(to now: Int64) {
        Self.logger.notice("The clock moved back to \(now, privacy: .public); dropping later history")
        pending.dropNewer(than: now)
        lastTickTime = nil
        guard let store else { return }
        enqueue { await self.purge(store, after: now) }
    }

    private func purgeIfWrittenInTheFuture(_ store: any HistoryStoring, now: Int64) async {
        do {
            guard let last = try await store.lastWriteTime(), last > now + Self.clockJumpTolerance else { return }
            Self.logger.notice("History was last written at \(last, privacy: .public), after now; purging")
            await purge(store, after: now)
        } catch {
            logOnce(error, "Couldn't read the last history write time")
        }
    }

    private func purge(_ store: any HistoryStoring, after now: Int64) async {
        do {
            try await store.purge(after: now)
        } catch {
            logOnce(error, "Couldn't purge history after the clock moved back")
        }
    }

    // MARK: - Helpers

    /// Runs `operation` after every store operation queued before it, and returns its result.
    private func serially<T: Sendable>(_ operation: @escaping @MainActor () async -> T) async -> T {
        let previous = queueTail
        let task = Task { @MainActor in
            await previous?.value
            return await operation()
        }
        queueTail = Task { @MainActor in _ = await task.value }
        return await task.value
    }

    /// Waits for every queued store operation; for tests.
    func waitForQueuedWork() async {
        await serially {}
    }

    /// Queues `operation` without waiting for it.
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = queueTail
        queueTail = Task { @MainActor in
            await previous?.value
            await operation()
        }
    }

    /// Logs `error` the first time an error of its kind is seen.
    private func logOnce(_ error: any Error, _ message: StaticString) {
        let kind = Self.kind(of: error)
        guard loggedFailures.insert(kind).inserted else { return }
        Self.logger.error("\(message, privacy: .public): \(String(describing: error), privacy: .public)")
    }

    private static func kind(of error: any Error) -> String {
        if case .sqlite(let code, _) = error as? HistoryStoreError { return "sqlite.\(code & 0xFF)" }
        return String(reflecting: type(of: error))
    }
}
