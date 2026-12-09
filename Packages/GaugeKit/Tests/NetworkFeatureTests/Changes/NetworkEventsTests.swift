import Testing

@testable import NetworkFeature

private let base = NetworkState(
    primaryInterface: "en0", ipv4: ["192.168.1.20"], ipv6: ["2001:db8::20"], wifiName: "HomeNet",
    isWiFiNameReadable: true, isOnline: true)

private func changed(_ change: (inout NetworkState) -> Void) -> NetworkState {
    var state = base
    change(&state)
    return state
}

@Suite struct NetworkEventsTests {
    @Test func theFirstStateRaisesNothing() {
        #expect(networkEvents(from: nil, to: base).isEmpty)
    }

    @Test func noChangeRaisesNothing() {
        #expect(networkEvents(from: base, to: base).isEmpty)
    }

    @Test func aNewPrimaryInterface() {
        let moved = changed { $0.primaryInterface = "en7" }
        let disconnected = changed { $0.primaryInterface = nil }
        #expect(networkEvents(from: base, to: moved) == [.primaryInterfaceChanged("en7")])
        #expect(networkEvents(from: base, to: disconnected) == [.primaryInterfaceChanged(nil)])
    }

    @Test func aNewIPv4Address() {
        #expect(networkEvents(from: base, to: changed { $0.ipv4 = ["10.0.0.4"] }) == [.localIPv4Changed(["10.0.0.4"])])
    }

    @Test func aNewIPv6Address() {
        #expect(networkEvents(from: base, to: changed { $0.ipv6 = [] }) == [.localIPv6Changed([])])
    }

    @Test func aNewWiFiNetwork() {
        #expect(networkEvents(from: base, to: changed { $0.wifiName = "Cafe" }) == [.wifiNetworkChanged("Cafe")])
        #expect(networkEvents(from: base, to: changed { $0.wifiName = nil }) == [.wifiNetworkChanged(nil)])
    }

    @Test func anUnreadableWiFiNameRaisesNothing() {
        let unreadable = changed {
            $0.wifiName = nil
            $0.isWiFiNameReadable = false
        }
        #expect(networkEvents(from: base, to: unreadable).isEmpty)
        #expect(networkEvents(from: unreadable, to: changed { $0.wifiName = "Cafe" }).isEmpty)
    }

    @Test func goingOfflineAndOnline() {
        let offline = changed { $0.isOnline = false }
        #expect(networkEvents(from: base, to: offline) == [.internetStatusChanged(isOnline: false)])
        #expect(networkEvents(from: offline, to: base) == [.internetStatusChanged(isOnline: true)])
    }

    @Test func anUnknownReachabilityRaisesNothing() {
        #expect(networkEvents(from: changed { $0.isOnline = nil }, to: base).isEmpty)
        #expect(networkEvents(from: base, to: changed { $0.isOnline = nil }).isEmpty)
    }

    @Test func severalChangesRaiseOneEventEachInOrder() {
        let moved = changed {
            $0.primaryInterface = "en7"
            $0.ipv4 = ["10.0.0.4"]
            $0.ipv6 = []
        }
        #expect(
            networkEvents(from: base, to: moved) == [
                .primaryInterfaceChanged("en7"), .localIPv4Changed(["10.0.0.4"]), .localIPv6Changed([]),
            ])
    }

    @Test @MainActor func observersHearEventsUntilCancelled() {
        let events = NetworkEvents()
        var heard: [NetworkEvent] = []
        let subscription = events.subscribe { heard.append($0) }
        events.publish(.internetStatusChanged(isOnline: false))
        subscription.cancel()
        events.publish(.internetStatusChanged(isOnline: true))
        #expect(heard == [.internetStatusChanged(isOnline: false)])
    }
}
