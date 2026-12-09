import Foundation

/// A change to the Mac's network, raised on ``NetworkEvents``.
public enum NetworkEvent: Equatable, Sendable {
    /// The interface the system routes through changed; `nil` when nothing is connected.
    case primaryInterfaceChanged(String?)
    /// The primary service's IPv4 addresses changed.
    case localIPv4Changed([String])
    /// The primary service's routable IPv6 addresses changed (link-local ones are ignored).
    case localIPv6Changed([String])
    /// The Wi-Fi network changed; `nil` when no longer on one. Raised only while the name is
    /// readable (Location allowed), before and after.
    case wifiNetworkChanged(String?)
    /// The internet became reachable (`true`) or unreachable.
    case internetStatusChanged(isOnline: Bool)
    /// The public address of `family` differs from the last one looked up successfully.
    case publicAddressChanged(IPFamily, String)
}

/// What change detection compares: the parts of the network state that raise events.
struct NetworkState: Equatable, Sendable {
    /// The BSD name of the primary interface.
    var primaryInterface: String?
    /// The primary service's IPv4 addresses.
    var ipv4: [String]
    /// The primary service's IPv6 addresses, without link-local ones.
    var ipv6: [String]
    /// The Wi-Fi network's name, when on one and readable.
    var wifiName: String?
    /// Whether the Wi-Fi name could be read at all (Location allowed).
    var isWiFiNameReadable: Bool
    /// Whether the internet is reachable; `nil` until the path monitor has reported.
    var isOnline: Bool?
}

/// The events that lead from `old` to `new`, in a fixed order; none for the first state.
///
/// Pure, so every event and every "no change" case is unit-tested.
func networkEvents(from old: NetworkState?, to new: NetworkState) -> [NetworkEvent] {
    guard let old else { return [] }
    var events: [NetworkEvent] = []
    if old.primaryInterface != new.primaryInterface { events.append(.primaryInterfaceChanged(new.primaryInterface)) }
    if old.ipv4 != new.ipv4 { events.append(.localIPv4Changed(new.ipv4)) }
    if old.ipv6 != new.ipv6 { events.append(.localIPv6Changed(new.ipv6)) }
    if old.isWiFiNameReadable, new.isWiFiNameReadable, old.wifiName != new.wifiName {
        events.append(.wifiNetworkChanged(new.wifiName))
    }
    if let wasOnline = old.isOnline, let isOnline = new.isOnline, wasOnline != isOnline {
        events.append(.internetStatusChanged(isOnline: isOnline))
    }
    return events
}

/// A small in-process stream of ``NetworkEvent``s: observers are called in order on the
/// main actor. Nothing leaves the process.
@MainActor
final class NetworkEvents {
    /// An observer's registration; cancel it to stop observing.
    @MainActor
    final class Subscription {
        private weak var events: NetworkEvents?
        private let id: UUID

        fileprivate init(events: NetworkEvents, id: UUID) {
            self.events = events
            self.id = id
        }

        /// Stops observing.
        func cancel() {
            events?.observers.removeAll { $0.id == id }
        }
    }

    private var observers: [(id: UUID, handler: @MainActor (NetworkEvent) -> Void)] = []

    /// Calls `handler` with every event published from now on.
    func subscribe(_ handler: @escaping @MainActor (NetworkEvent) -> Void) -> Subscription {
        let id = UUID()
        observers.append((id, handler))
        return Subscription(events: self, id: id)
    }

    /// Calls every observer with `event`.
    func publish(_ event: NetworkEvent) {
        for observer in observers { observer.handler(event) }
    }
}
