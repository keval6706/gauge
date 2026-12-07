import Foundation
import Testing

@testable import NetworkFeature

@Suite @MainActor struct NetworkDetailViewTests {
    private let en = Locale(identifier: "en_US")

    @Test func peakQualifierUsesTheChartPeak() {
        #expect(NetworkHistoryTile.qualifier(peak: 1_000_000, locale: en) == "Peak 1 MB/s")
        #expect(NetworkHistoryTile.qualifier(peak: 6_500_000, locale: en) == "Peak 6.5 MB/s")
    }

    @Test func detailLinesPutTheAddressAndTheWiFiDetailOnTheirOwnLines() {
        let wifi = "−50 dBm · 866 Mbps · Channel 44 (5 GHz)"
        let lines = NetworkInterfacesTile.detailLines(address: "192.168.29.86", wifiDetail: wifi)
        #expect(lines == ["192.168.29.86", wifi])
        #expect(NetworkInterfacesTile.detailLines(address: "192.168.1.20", wifiDetail: nil) == ["192.168.1.20"])
        #expect(NetworkInterfacesTile.detailLines(address: nil, wifiDetail: "−52 dBm") == ["−52 dBm"])
        #expect(NetworkInterfacesTile.detailLines(address: nil, wifiDetail: nil).isEmpty)
    }
}
