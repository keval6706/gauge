import AppKit
import Testing

@testable import NetworkFeature

/// Pure geometry: no windows.
@Suite struct SideMenuPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1_000, height: 800)

    @Test func opensOnTheRightWhenThereIsRoom() {
        let dropdown = CGRect(x: 400, y: 200, width: 320, height: 500)
        #expect(SideMenuPlacement.edge(menuWidth: 120, dropdown: dropdown, screen: screen) == .maxX)
    }

    @Test func opensOnTheLeftWhenTheRightSideHasNoRoom() {
        let dropdown = CGRect(x: 600, y: 200, width: 320, height: 500)
        #expect(SideMenuPlacement.edge(menuWidth: 120, dropdown: dropdown, screen: screen) == .minX)
    }

    /// The popover points at the row's height across the whole dropdown, so its arrow lands
    /// on the dropdown's edge, level with the row's centre.
    @Test func pointsAtTheDropdownsEdgeLevelWithTheRow() {
        let content = CGRect(x: 0, y: 0, width: 320, height: 600)
        let row = CGRect(x: 21, y: 334, width: 278, height: 16)
        let rect = SideMenuPlacement.positioningRect(row: row, content: content)
        #expect(rect.minX == content.minX && rect.maxX == content.maxX)
        #expect(rect.midY == row.midY && rect.height == row.height)
    }

    /// Native menu geometry: 22-point items, the same inset on every side, and two items
    /// that fill a popover's minimum height.
    @Test func usesNativeMenuGeometry() {
        #expect(SideMenuPlacement.itemHeight == 22)
        #expect(2 * SideMenuPlacement.itemHeight + 2 * SideMenuPlacement.inset == 60)
        #expect((10...12).contains(SideMenuPlacement.itemPadding))
        #expect(SideMenuPlacement.highlightRadius == 5)
    }
}
