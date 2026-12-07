import Testing

@testable import SystemKit

@Suite struct NetworkServicesTests {
    @Test func hiddenServicesAndBridgeMembersAreNotListed() {
        let interfaces: [NetworkServices.ServiceInterface] = [
            .init(bsdName: "en0", isHidden: false),
            .init(bsdName: "en4", isHidden: true),
            .init(bsdName: "en1", isHidden: false),
            .init(bsdName: "bridge0", isHidden: false),
            .init(bsdName: "en11", isHidden: false),
        ]
        let listed = NetworkServices.listedNames(interfaces, bridgeMembers: ["en1", "en2", "en3"])
        #expect(listed == ["en0", "bridge0", "en11"])
    }

    @Test func portsAreMarkedFromTheListedServices() {
        let listed = NetworkServices.listedInterfaceNames()
        for port in HardwarePorts.all() {
            #expect(port.hasNetworkService == listed.contains(port.bsdName))
        }
    }
}
