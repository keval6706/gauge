import Testing

@testable import SystemKit

@Suite struct NetworkInterfacesTests {
    @Test func loopbackIsListedWithItsIPv4Address() throws {
        let lo = try #require(try NetworkInterfaces.current().first { $0.name == "lo0" })
        #expect(lo.isLoopback && lo.isUp)
        #expect(lo.ipv4.contains("127.0.0.1"))
    }

    @Test func interfaceNamesAreUnique() throws {
        let names = try NetworkInterfaces.current().map(\.name)
        #expect(Set(names).count == names.count)
    }

    @Test func ipv6AddressesAreNumeric() throws {  // NI_NUMERICHOST: no DNS lookups
        for record in try NetworkInterfaces.current() {
            for address in record.ipv6 { #expect(address.contains(":")) }
        }
    }
}

@Suite struct InterfaceBaudRateTests {
    @Test func baudRateIsNilOrPositive() throws {
        for record in try NetworkInterfaces.current() {
            if let baud = record.baudRate { #expect(baud > 0) }
        }
    }
}
