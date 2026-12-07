import Testing

@testable import SystemKit

@Suite struct HardwarePortsTests {
    @Test func portsHaveUniqueNonEmptyNames() {
        let ports = HardwarePorts.all()
        #expect(Set(ports.map(\.bsdName)).count == ports.count)
        #expect(ports.allSatisfy { !$0.bsdName.isEmpty && !$0.displayName.isEmpty })
    }

    @Test func primaryInterfaceIsNilOrAKnownInterface() throws {
        guard let primary = HardwarePorts.primaryInterfaceName() else { return }
        #expect(try NetworkInterfaces.current().contains { $0.name == primary })
    }
}
