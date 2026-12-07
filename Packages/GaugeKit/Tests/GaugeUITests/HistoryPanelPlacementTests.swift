import CoreGraphics
import Testing

@testable import GaugeUI

@Suite struct HistoryPanelPlacementTests {
    private let visible = CGRect(x: 0, y: 0, width: 1_600, height: 1_000)
    private let size = CGSize(width: 600, height: 320)

    @Test func sitsFlushAgainstTheDropdown() {
        #expect(HistoryPanelPlacement.gap == 0)
    }

    @Test func placesLeftWhenItFits() {
        let anchor = CGRect(x: 1_000, y: 400, width: 320, height: 500)
        let frame = HistoryPanelPlacement.frame(size: size, beside: anchor, in: visible)
        #expect(frame.minX == 400)
        #expect(frame.maxX == anchor.minX)
        #expect(frame.maxY == 900)
        #expect(frame.size == size)
    }

    @Test func placesRightWhenLeftIsTooNarrow() {
        let anchor = CGRect(x: 100, y: 400, width: 320, height: 500)
        let frame = HistoryPanelPlacement.frame(size: size, beside: anchor, in: visible)
        #expect(frame.minX == 420)
        #expect(frame.minX == anchor.maxX)
        #expect(frame.maxY == 900)
    }

    @Test func clampsInsideVisibleFrameWhenNeitherFits() {
        let narrow = CGRect(x: 0, y: 0, width: 1_000, height: 1_000)
        let anchor = CGRect(x: 400, y: 100, width: 320, height: 150)
        let frame = HistoryPanelPlacement.frame(size: size, beside: anchor, in: narrow)
        #expect(narrow.contains(frame))
        #expect(frame.size == size)
        // Top-aligned would put the bottom at -70, so it is pushed up to the visible bottom.
        #expect(frame.minY == 0)
    }
}
