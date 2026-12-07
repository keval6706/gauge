import GaugeCore
import Observation
import SystemKit
import os

/// What identifies the network the Mac is on: the primary interface and every routable address.
///
/// The public address is looked up again only when this changes. The primary interface is
/// read only while the dropdown is open, so an unknown one on either side isn't a change.
struct NetworkIdentity: Equatable {
    private static let linkLocalIPv6Prefix = "fe80:"

    /// The BSD name of the primary interface, when it was read.
    let primary: String?
    /// The addresses of every interface that isn't loopback, without IPv6 link-local ones.
    let addresses: Set<String>

    init(primary: String?, addresses: Set<String>) {
        self.primary = primary
        self.addresses = addresses
    }

    /// The identity of the network in `snapshot`.
    init(_ snapshot: NetworkSnapshot) {
        let addresses = snapshot.interfaces.filter { !$0.isLoopback }.flatMap { $0.ipv4 + $0.ipv6 }
        self.init(
            primary: snapshot.primaryInterface,
            addresses: Set(addresses.filter { !$0.lowercased().hasPrefix(Self.linkLocalIPv6Prefix) }))
    }

    /// Whether `other` is a different network.
    func differs(from other: NetworkIdentity) -> Bool {
        guard addresses == other.addresses else { return true }
        guard let primary, let otherPrimary = other.primary else { return false }
        return primary != otherPrimary
    }

    /// `other`, keeping this primary interface when `other` doesn't know it.
    func updated(with other: NetworkIdentity) -> NetworkIdentity {
        NetworkIdentity(primary: other.primary ?? primary, addresses: other.addresses)
    }
}

/// The public IPv4 and IPv6 lookups, cached per network.
///
/// The monitor calls ``open(network:)`` when the dropdown opens with the setting on, and
/// ``observe(network:isOpen:)`` on every snapshot. A family is asked once per network: on
/// the first open, again after a network change, and on a later open if it failed.
/// Nothing here starts a request while the dropdown is closed.
@MainActor
@Observable
final class PublicAddressModel {
    /// The IPv4 lookup.
    private(set) var ipv4: PublicLookup = .idle
    /// The IPv6 lookup.
    private(set) var ipv6: PublicLookup = .idle

    /// What the tile shows.
    var section: PublicAddressSection { PublicAddressSection(ipv4: ipv4, ipv6: ipv6) }

    @ObservationIgnored private let provider: any PublicAddressProviding
    @ObservationIgnored private var network: NetworkIdentity?
    @ObservationIgnored private var tasks: [IPFamily: Task<Void, Never>] = [:]
    /// Bumped whenever results in flight must be dropped (close, network change, reset).
    @ObservationIgnored private var generation = 0
    /// Families whose last lookup failed, so a failure is logged once, not on every attempt.
    @ObservationIgnored private var failing: Set<IPFamily> = []
    @ObservationIgnored private let logger = Log.logger(category: "network")

    init(provider: any PublicAddressProviding) {
        self.provider = provider
    }

    /// The dropdown opened: forget the cache if the network changed, then look up each
    /// family that has no answer yet or failed last time.
    func open(network current: NetworkIdentity?) {
        if let current { adopt(current) }
        for family in IPFamily.allCases where [.idle, .failed].contains(lookup(family)) {
            start(family)
        }
    }

    /// A new snapshot arrived. After a network change the cache is cleared, and refilled
    /// only if the dropdown `isOpen`.
    func observe(network current: NetworkIdentity, isOpen: Bool) {
        guard adopt(current) else { return }
        guard isOpen else { return }
        for family in IPFamily.allCases { start(family) }
    }

    /// The dropdown closed: cancel lookups in flight. Answers already in stay cached.
    func close() {
        guard !tasks.isEmpty else { return }
        cancelInFlight()
        if ipv4 == .loading { ipv4 = .idle }
        if ipv6 == .loading { ipv6 = .idle }
    }

    /// Forgets everything, for when the setting is turned off.
    func reset() {
        cancelInFlight()
        network = nil
        ipv4 = .idle
        ipv6 = .idle
    }

    /// Records `current`, clearing the cache when it is a different network.
    /// - Returns: Whether the network changed.
    @discardableResult private func adopt(_ current: NetworkIdentity) -> Bool {
        guard let known = network else {
            network = current
            return false
        }
        network = known.updated(with: current)
        guard known.differs(from: current) else { return false }
        logger.info("Network changed; forgetting the public addresses")
        cancelInFlight()
        ipv4 = .idle
        ipv6 = .idle
        return true
    }

    private func cancelInFlight() {
        generation += 1
        for task in tasks.values { task.cancel() }
        tasks = [:]
    }

    private func start(_ family: IPFamily) {
        guard tasks[family] == nil else { return }
        set(family, .loading)
        let generation = generation
        tasks[family] = Task { [weak self, provider] in
            let result: Result<PublicAddressInfo, any Error>
            do {
                result = .success(try await provider.lookUp(family))
            } catch {
                result = .failure(error)
            }
            self?.finish(family, result, generation: generation)
        }
    }

    private func finish(_ family: IPFamily, _ result: Result<PublicAddressInfo, any Error>, generation: Int) {
        guard generation == self.generation else { return }
        tasks[family] = nil
        switch result {
        case .success(let info):
            if failing.remove(family) != nil {
                logger.info("Public \(String(describing: family), privacy: .public) address available again")
            }
            set(family, .loaded(info))
        case .failure(let error):
            if failing.insert(family).inserted {
                logger.error(
                    """
                    Public \(String(describing: family), privacy: .public) address lookup failed: \
                    \(String(describing: error), privacy: .public)
                    """)
            }
            set(family, .failed)
        }
    }

    private func lookup(_ family: IPFamily) -> PublicLookup {
        family == .ipv4 ? ipv4 : ipv6
    }

    private func set(_ family: IPFamily, _ lookup: PublicLookup) {
        switch family {
        case .ipv4: ipv4 = lookup
        case .ipv6: ipv6 = lookup
        }
    }
}
