import AppKit
import Testing

@testable import NetworkFeature

/// Pure geometry: no windows. Where the menu opens is pinned in GaugeUI's
/// `HoverPopoverPlacementTests`.
@Suite struct SideMenuPlacementTests {
    /// Native menu geometry: 22-point items, the same inset on every side, and two items
    /// that fill a popover's minimum height.
    @Test func usesNativeMenuGeometry() {
        #expect(SideMenuPlacement.itemHeight == 22)
        #expect(2 * SideMenuPlacement.itemHeight + 2 * SideMenuPlacement.inset == 60)
        #expect((10...12).contains(SideMenuPlacement.itemPadding))
        #expect(SideMenuPlacement.highlightRadius == 5)
    }
}
