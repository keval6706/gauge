import Foundation
import SystemKit
import Testing

@testable import NetworkFeature

@Suite struct AddressesPresentationTests {
    private let ports = [HardwarePort.en0Wifi]

    @Test func listsTheInterfaceAddressesRoutersDNSAndVPN() {
        let entries = AddressesPresentation.entries(configuration: .wifi(), ports: ports)
        #expect(entries.map(\.kind) == [.interface, .ipv4, .ipv6, .router, .ipv6Router, .dns, .dns, .vpn])
        #expect(
            entries.map(\.value) == [
                "Wi-Fi (en0)", "192.168.1.20", "2001:db8::20", "192.168.1.1", "fe80::1", "192.168.1.1",
                "2001:db8::53", "Not connected",
            ])
    }

    @Test func skipsLinkLocalIPv6Addresses() {
        let entries = AddressesPresentation.entries(configuration: .wifi(ipv6: ["fe80::20%en0"]), ports: ports)
        #expect(!entries.contains { $0.kind == .ipv6 })
    }

    @Test func showsAConnectedVPN() {
        let entries = AddressesPresentation.entries(configuration: .wifi(vpn: "utun3"), ports: ports)
        #expect(entries.last?.value == "Connected (utun3)")
    }

    @Test func nothingIsListedBeforeTheFirstRead() {
        #expect(AddressesPresentation.entries(configuration: nil, ports: ports).isEmpty)
    }

    @Test func onlyAddressesCopy() {
        let entries = AddressesPresentation.entries(configuration: .wifi(), ports: ports)
        #expect(entries.filter(\.isCopyable).map(\.kind) == [.ipv4, .ipv6, .router, .ipv6Router, .dns, .dns])
        #expect(entries[1].spokenLabel == "IPv4, 192.168.1.20")
    }

    @Test func aTunnelIsNamedByItsBSDName() {
        #expect(AddressesPresentation.interfaceName("utun3", ports: ports) == "utun3")
    }
}
