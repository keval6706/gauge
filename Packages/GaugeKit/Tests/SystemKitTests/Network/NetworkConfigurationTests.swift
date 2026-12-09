import Foundation
import Testing

@testable import SystemKit

/// Dynamic store values as recorded on a Mac on Wi-Fi with an idle system tunnel.
private func wifiValues() -> [String: Any] {
    [
        "State:/Network/Global/IPv4": [
            "PrimaryInterface": "en0", "PrimaryService": "WIFI", "Router": "192.168.1.1",
        ],
        "State:/Network/Global/IPv6": ["PrimaryInterface": "en0", "Router": "fe80::1"],
        "State:/Network/Global/DNS": ["ServerAddresses": ["2001:db8::53", "192.168.1.1"]],
        "State:/Network/Service/WIFI/IPv4": [
            "Addresses": ["192.168.1.20"], "InterfaceName": "en0", "Router": "192.168.1.1",
        ],
        "State:/Network/Service/WIFI/IPv6": [
            "Addresses": ["2001:db8::20", "fe80::20%en0"], "InterfaceName": "en0", "Router": "fe80::1",
        ],
        "State:/Network/Service/TUN": ["PrimaryRank": "Scoped"],
        "State:/Network/Service/TUN/IPv6": [
            "Addresses": ["fe80::5%utun5"], "InterfaceName": "utun5", "Router": "fe80::",
        ],
    ]
}

@Suite struct NetworkConfigurationTests {
    @Test func readsThePrimaryInterfaceRoutersAndDNS() {
        let configuration = DynamicStoreNetwork.parse(wifiValues())
        #expect(configuration.primaryInterface == "en0")
        #expect(configuration.primaryService == "WIFI")
        #expect(configuration.ipv4Router == "192.168.1.1")
        #expect(configuration.ipv6Router == "fe80::1")
        #expect(configuration.dnsServers == ["2001:db8::53", "192.168.1.1"])
    }

    @Test func readsEachServicesAddresses() throws {
        let configuration = DynamicStoreNetwork.parse(wifiValues())
        #expect(configuration.services.map(\.serviceID) == ["TUN", "WIFI"])
        let primary = try #require(configuration.primaryServiceState)
        #expect(primary.interfaceName == "en0")
        #expect(primary.ipv4 == ["192.168.1.20"])
        #expect(primary.ipv6 == ["2001:db8::20", "fe80::20%en0"])
        #expect(configuration.services.first?.isScoped == true)
    }

    @Test func ignoresValuesOfTheWrongType() {
        let configuration = DynamicStoreNetwork.parse([
            "State:/Network/Global/IPv4": ["PrimaryInterface": 7, "Router": ""],
            "State:/Network/Global/DNS": ["ServerAddresses": "8.8.8.8"],
            "State:/Network/Service/X/IPv4": "junk",
        ])
        #expect(configuration == .empty)
    }

    @Test func anIdleSystemTunnelIsNotAVPN() {
        #expect(DynamicStoreNetwork.parse(wifiValues()).vpnInterface == nil)
    }

    @Test(arguments: ["utun3", "ipsec0", "ppp0"])
    func aTunnelAsThePrimaryInterfaceIsAVPN(name: String) {
        var values = wifiValues()
        values["State:/Network/Global/IPv4"] = ["PrimaryInterface": name]
        #expect(DynamicStoreNetwork.parse(values).vpnInterface == name)
    }

    @Test func aSplitTunnelWithAnAddressIsAVPN() {
        var values = wifiValues()
        values["State:/Network/Service/VPN/IPv4"] = ["Addresses": ["10.8.0.2"], "InterfaceName": "utun3"]
        #expect(DynamicStoreNetwork.parse(values).vpnInterface == "utun3")
    }

    @Test func aTunnelThatOverridesThePrimaryIsAVPN() {
        var values = wifiValues()
        values["State:/Network/Service/VPN/IPv6"] = [
            "Addresses": ["fe80::9%utun8"], "InterfaceName": "utun8", "OverridePrimary": 1,
        ]
        #expect(DynamicStoreNetwork.parse(values).vpnInterface == "utun8")
    }

    @Test func aScopedTunnelWithAnAddressIsNotAVPN() {
        var values = wifiValues()
        values["State:/Network/Service/VPN"] = ["PrimaryRank": "Never"]
        values["State:/Network/Service/VPN/IPv4"] = ["Addresses": ["10.8.0.2"], "InterfaceName": "utun3"]
        #expect(DynamicStoreNetwork.parse(values).vpnInterface == nil)
    }

    @Test func readsTheLiveStoreWithoutCrashing() {
        _ = DynamicStoreNetwork.current()
    }
}
