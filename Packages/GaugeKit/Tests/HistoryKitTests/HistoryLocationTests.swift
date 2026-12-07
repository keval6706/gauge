import Foundation
import Testing

@testable import HistoryKit

@Suite struct HistoryLocationTests {
    @Test func directoryUsesBundleIDOrGauge() {
        let support = URL(fileURLWithPath: "/tmp/AS", isDirectory: true)
        let named = HistoryLocation.directory(applicationSupport: support, bundleID: "io.x.gauge")
        #expect(named.path == "/tmp/AS/io.x.gauge")
        #expect(HistoryLocation.directory(applicationSupport: support, bundleID: nil).path == "/tmp/AS/Gauge")
    }
}
