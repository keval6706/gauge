import Testing

@testable import NetworkFeature

@Suite struct SystemNetworkReaderTests {
    @Test func realReaderListsLoopback() throws {
        let reader = SystemNetworkReader()
        let snapshot = try reader.read(includeWiFi: false)
        #expect(snapshot.interfaces.contains { $0.name == "lo0" })
        #expect(snapshot.wifi == nil)
        // A second read reuses the cached ports, which still match a fresh list.
        #expect(try reader.read(includeWiFi: false).ports == snapshot.ports)
    }
}
