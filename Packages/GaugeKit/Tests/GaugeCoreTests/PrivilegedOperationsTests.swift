import Testing

@testable import GaugeCore

@Suite struct PrivilegedOperationsTests {
    @Test func noPrivilegedOperationsUnavailable() {
        #expect(NoPrivilegedOperations().isAvailable == false)
    }
}
