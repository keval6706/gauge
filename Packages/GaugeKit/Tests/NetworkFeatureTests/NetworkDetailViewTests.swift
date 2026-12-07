import Foundation
import Testing

@testable import NetworkFeature

@Suite @MainActor struct NetworkDetailViewTests {
    private let en = Locale(identifier: "en_US")

    @Test func peakQualifierUsesTheChartPeak() {
        #expect(NetworkHistoryTile.qualifier(peak: 1_000_000, locale: en) == "Peak 1 MB/s")
        #expect(NetworkHistoryTile.qualifier(peak: 6_500_000, locale: en) == "Peak 6.5 MB/s")
    }

    @Test func addressLineJoinsTheAddressAndTheWiFiDetail() {
        #expect(NetworkInterfacesTile.addressLine(address: "192.168.1.20", wifiDetail: nil) == "192.168.1.20")
        #expect(NetworkInterfacesTile.addressLine(address: nil, wifiDetail: "−52 dBm") == "−52 dBm")
        #expect(NetworkInterfacesTile.addressLine(address: nil, wifiDetail: nil) == nil)
    }
}
