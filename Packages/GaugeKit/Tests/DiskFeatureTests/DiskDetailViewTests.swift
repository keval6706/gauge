import GaugeCore
import Testing

@testable import DiskFeature

@Suite @MainActor struct DiskDetailViewTests {
    @Test func contextNamesTheStartupVolumeAndFreeSpace() {
        let disk = volume("Macintosh HD", id: "/", startup: true, total: 494_000_000_000, free: 124_000_000_000)
        #expect(DiskDetailView.context(for: disk) == "Macintosh HD · \(Formatters.bytes(124_000_000_000)) free")
        #expect(DiskDetailView.context(for: nil) == nil)
    }

    @Test func usageTextIsUsedOfTotal() {
        let disk = volume("Macintosh HD", total: 494_000_000_000, free: 124_000_000_000)
        #expect(
            DiskVolumesTile.usageText(disk)
                == "\(Formatters.bytes(370_000_000_000)) of \(Formatters.bytes(494_000_000_000))")
        #expect(DiskVolumesTile.usageText(volume("Empty", total: 0, free: 0)) == "—")
    }

    @Test func tagNamesEveryNonInternalKind() {
        #expect(DiskVolumesTile.tag(for: .internal) == nil)
        #expect(DiskVolumesTile.tag(for: .external).map { String(localized: $0) } == "External")
        #expect(DiskVolumesTile.tag(for: .diskImage).map { String(localized: $0) } == "Disk Image")
        #expect(DiskVolumesTile.tag(for: .network).map { String(localized: $0) } == "Network")
    }

    @Test func accessibilityLabelAddsTheTag() {
        #expect(DiskVolumesTile.accessibilityLabel(volume("Macintosh HD")) == "Macintosh HD")
        #expect(DiskVolumesTile.accessibilityLabel(volume("USB", kind: .external)) == "USB, External")
    }

    @Test func peakHasAOneMegabytePerSecondFloor() {
        #expect(DiskActivityTile.peak([]) == 1_000_000)
        #expect(DiskActivityTile.peak([DiskRates(readBytesPerSecond: 5e6, writeBytesPerSecond: 8e6)]) == 8e6)
    }
}
