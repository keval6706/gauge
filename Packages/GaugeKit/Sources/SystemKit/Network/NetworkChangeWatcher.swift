// Hand-written over SCDynamicStore notifications and NWPathMonitor: no maintained Swift
// library watches both.
import Foundation
import Network
import SystemConfiguration
import os

/// Tells when the routing changes and when the internet becomes reachable or unreachable.
///
/// Event-driven, never polled: the dynamic store notifies on changes to
/// ``DynamicStoreNetwork/watchedKeys`` and ``DynamicStoreNetwork/watchedPatterns``, and an
/// `NWPathMonitor` reports whether a path to the internet is satisfied. Handlers run on a
/// private queue. Purely local: nothing is sent.
public final class NetworkChangeWatcher: Sendable {
    /// The handlers the store's C callback reaches through its context pointer.
    private final class Handlers: Sendable {
        let configuration: @Sendable () -> Void
        let reachability: @Sendable (Bool) -> Void

        init(configuration: @escaping @Sendable () -> Void, reachability: @escaping @Sendable (Bool) -> Void) {
            self.configuration = configuration
            self.reachability = reachability
        }
    }

    private struct Running {
        var store: SCDynamicStore?
        var monitor: NWPathMonitor
        var handlers: Handlers
    }

    private static let storeName = "Gauge.changes"

    private let queue = DispatchQueue(label: "com.gauge.network.changes")
    private let running = OSAllocatedUnfairLock<Running?>(uncheckedState: nil)

    /// Creates a watcher; nothing is watched until ``start(onConfigurationChange:onReachabilityChange:)``.
    public init() {}

    /// Starts watching, replacing any earlier handlers.
    ///
    /// - Returns: `false` when the dynamic store couldn't be opened, so routing changes
    ///   won't be reported (reachability still is).
    /// - Parameters:
    ///   - onConfigurationChange: Called after the routing, addresses, DNS or Wi-Fi network change.
    ///   - onReachabilityChange: Called with whether the internet is reachable, once at start
    ///     and after every change.
    @discardableResult
    public func start(
        onConfigurationChange: @escaping @Sendable () -> Void, onReachabilityChange: @escaping @Sendable (Bool) -> Void
    ) -> Bool {
        stop()
        let handlers = Handlers(configuration: onConfigurationChange, reachability: onReachabilityChange)
        var context = SCDynamicStoreContext(
            version: 0, info: Unmanaged.passUnretained(handlers).toOpaque(), retain: nil, release: nil,
            copyDescription: nil)
        let callback: SCDynamicStoreCallBack = { _, _, info in
            guard let info else { return }
            Unmanaged<Handlers>.fromOpaque(info).takeUnretainedValue().configuration()
        }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in handlers.reachability(path.status == .satisfied) }
        monitor.start(queue: queue)
        let store = SCDynamicStoreCreate(nil, Self.storeName as CFString, callback, &context)
        if let store {
            SCDynamicStoreSetNotificationKeys(
                store, DynamicStoreNetwork.watchedKeys as CFArray, DynamicStoreNetwork.watchedPatterns as CFArray)
            SCDynamicStoreSetDispatchQueue(store, queue)
        }
        running.withLockUnchecked { $0 = Running(store: store, monitor: monitor, handlers: handlers) }
        return store != nil
    }

    /// Stops watching. Handlers already queued may still run once.
    public func stop() {
        guard
            let current = running.withLockUnchecked({ state -> Running? in
                defer { state = nil }
                return state
            })
        else { return }
        if let store = current.store { SCDynamicStoreSetDispatchQueue(store, nil) }
        current.monitor.cancel()
        // Keep the handlers alive until callbacks already queued have run.
        let handlers = current.handlers
        queue.async { withExtendedLifetime(handlers) {} }
    }

    deinit {
        stop()
    }
}
