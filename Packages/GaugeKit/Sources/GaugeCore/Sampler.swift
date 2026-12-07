/// When in a tick a handler runs.
public enum SamplerPhase: Sendable {
    /// With the other samplers.
    case sample
    /// After every `.sample` handler of the tick has finished.
    case afterSample
}

/// A shared timer that fans a single sampling tick out to every subscriber.
///
/// One `Task` loop on the main actor fires all registered handlers immediately
/// on `start()`, then once per `interval`.
@MainActor
public final class Sampler {
    /// Time between ticks. Changing it while running restarts the loop; the
    /// next tick fires after the new interval.
    public var interval: Duration {
        didSet {
            guard interval != oldValue, isRunning else { return }
            stop()
            start(fireImmediately: false)
        }
    }

    /// Whether the sampling loop is currently active.
    public var isRunning: Bool { loop != nil }

    private var handlers: [ObjectIdentifier: @MainActor () async -> Void] = [:]
    private var afterHandlers: [ObjectIdentifier: @MainActor () async -> Void] = [:]
    private var loop: Task<Void, Never>?

    /// Creates a stopped sampler.
    public init(interval: Duration = .seconds(2)) {
        self.interval = interval
    }

    isolated deinit {
        loop?.cancel()
    }

    /// Registers `handler` to run on every tick. Keep the returned subscription
    /// alive; cancelling it or letting it deallocate unsubscribes the handler.
    ///
    /// `.afterSample` handlers run after every `.sample` handler of the same tick.
    public func subscribe(
        phase: SamplerPhase = .sample, _ handler: @escaping @MainActor () async -> Void
    ) -> SamplerSubscription {
        let subscription = SamplerSubscription(sampler: self)
        let id = ObjectIdentifier(subscription)
        switch phase {
        case .sample: handlers[id] = handler
        case .afterSample: afterHandlers[id] = handler
        }
        return subscription
    }

    /// Starts the loop, firing all handlers once immediately. No-op if running.
    public func start() {
        start(fireImmediately: true)
    }

    /// Stops the loop. Handlers stay registered.
    public func stop() {
        loop?.cancel()
        loop = nil
    }

    fileprivate func remove(_ id: ObjectIdentifier) {
        handlers[id] = nil
        afterHandlers[id] = nil
    }

    private func start(fireImmediately: Bool) {
        guard loop == nil else { return }
        let interval = self.interval
        loop = Task { [weak self] in
            var fire = fireImmediately
            while !Task.isCancelled {
                // Hold a strong reference only for the duration of one tick.
                guard let sampler = self else { return }
                if fire { await sampler.fireAll() }
                fire = true
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }

    private func fireAll() async {
        await fire(\.handlers)
        await fire(\.afterHandlers)
    }

    private func fire(_ keyPath: KeyPath<Sampler, [ObjectIdentifier: @MainActor () async -> Void]>)
        async
    {
        for (id, handler) in self[keyPath: keyPath] {
            // A handler may have been cancelled by an earlier one in this pass.
            guard self[keyPath: keyPath][id] != nil, !Task.isCancelled else { continue }
            await handler()
        }
    }
}

/// A handle for a `Sampler` handler registration.
@MainActor
public final class SamplerSubscription {
    private weak var sampler: Sampler?

    fileprivate init(sampler: Sampler) {
        self.sampler = sampler
    }

    /// Unsubscribes the handler. Safe to call more than once.
    public func cancel() {
        sampler?.remove(ObjectIdentifier(self))
        sampler = nil
    }

    isolated deinit {
        cancel()
    }
}
