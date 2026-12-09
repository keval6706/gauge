import GaugeCore
import Observation
import SystemKit
import os

/// The routing state (addresses, routers, DNS, VPN) and internet reachability, kept current
/// by change notifications while the feature runs, and the source of ``NetworkEvents``.
///
/// Nothing is polled: the state is read once at ``start()`` and again after each change the
/// watcher reports. Reads run off the main actor; a read that finishes after a newer one
/// is dropped. While paused (``setPaused(_:)``) it doesn't watch; on resume it reads again
/// and raises events for whatever changed during the pause.
@MainActor
@Observable
final class LocalNetworkModel {
    /// The latest routing state; `nil` until the first read finishes.
    private(set) var configuration: NetworkConfiguration?
    /// Whether the internet is reachable; `nil` until the path monitor reports.
    private(set) var isOnline: Bool?

    /// The stream the changes are published on.
    @ObservationIgnored let events: NetworkEvents
    /// Whether the app may read the Wi-Fi name (Location allowed), asked at each read.
    @ObservationIgnored var isWiFiNameReadable: @MainActor () -> Bool = { false }

    @ObservationIgnored private let watcher: any NetworkChangeWatching
    @ObservationIgnored private let reader: any NetworkConfigurationReading
    @ObservationIgnored private var state: NetworkState?
    @ObservationIgnored private var readGeneration = 0
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var isPaused = false
    @ObservationIgnored private var isWatching = false
    @ObservationIgnored private let logger = Log.logger(category: "network")

    init(watcher: any NetworkChangeWatching, reader: any NetworkConfigurationReading, events: NetworkEvents) {
        self.watcher = watcher
        self.reader = reader
        self.events = events
    }

    /// The tunnel interface of a connected VPN, or `nil`.
    var vpnInterface: String? { configuration?.vpnInterface }

    /// Starts watching and reads the state at once. The first state raises no events.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        guard !isPaused else { return }
        startWatching()
        refresh()
    }

    /// Stops watching. The next ``start()`` begins afresh, raising no events for what
    /// changed in between, and the internet reads as unknown until it reports.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        stopWatching()
        state = nil
        isOnline = nil
    }

    /// Stops watching while paused, keeping the state; resuming watches again and reads at
    /// once, raising events for what changed during the pause.
    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        guard isRunning else { return }
        if paused {
            stopWatching()
        } else {
            startWatching()
            refresh()
        }
    }

    /// Reads the routing state and Wi-Fi name off the main actor, then applies them.
    func refresh() {
        guard isRunning, !isPaused else { return }
        readGeneration += 1
        let generation = readGeneration
        let readsName = isWiFiNameReadable()
        Task { [reader] in
            let read = await Task.detached(priority: .utility) {
                (reader.configuration(), readsName ? reader.wifiName() : nil)
            }.value
            self.apply(read.0, wifiName: read.1, readsName: readsName, generation: generation)
        }
    }

    private func startWatching() {
        guard !isWatching else { return }
        isWatching = true
        let watching = watcher.start(
            onConfigurationChange: { [weak self] in
                Task { @MainActor in self?.refresh() }
            },
            onReachabilityChange: { [weak self] online in
                Task { @MainActor in self?.reachabilityDidChange(online) }
            })
        if !watching {
            logger.error("Couldn't watch the dynamic store; address changes won't be noticed")
        }
    }

    /// Stops watching and drops any read in flight.
    private func stopWatching() {
        guard isWatching else { return }
        isWatching = false
        watcher.stop()
        readGeneration += 1
    }

    private func reachabilityDidChange(_ online: Bool) {
        guard isRunning, !isPaused, isOnline != online else { return }
        isOnline = online
        guard let state else { return }
        var next = state
        next.isOnline = online
        advance(to: next)
    }

    private func apply(_ configuration: NetworkConfiguration, wifiName: String?, readsName: Bool, generation: Int) {
        guard isRunning, !isPaused, generation == readGeneration else { return }
        if self.configuration != configuration { self.configuration = configuration }
        let primary = configuration.primaryServiceState
        advance(
            to: NetworkState(
                primaryInterface: configuration.primaryInterface, ipv4: primary?.ipv4 ?? [],
                ipv6: (primary?.ipv6 ?? []).filter { !NetworkConfiguration.isLinkLocal($0) }, wifiName: wifiName,
                isWiFiNameReadable: readsName, isOnline: isOnline))
    }

    private func advance(to next: NetworkState) {
        let events = networkEvents(from: state, to: next)
        state = next
        for event in events {
            logger.debug("Network event: \(String(describing: event), privacy: .private)")
            self.events.publish(event)
        }
    }
}
