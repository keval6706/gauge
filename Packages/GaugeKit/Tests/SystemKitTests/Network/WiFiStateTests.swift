import Testing

@testable import SystemKit

@Suite struct WiFiStateTests {
    @Test func zeroRSSIMeansNotAssociated() {
        #expect(WiFi.normalizedRSSI(0) == nil)
        #expect(WiFi.normalizedRSSI(-52) == -52)
    }

    @Test func currentWiFiIsNilOrNamed() {
        if let wifi = WiFi.current() { #expect(!wifi.interfaceName.isEmpty) }
    }
}
