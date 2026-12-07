import CoreGraphics
import Testing

@testable import NetworkFeature

@Suite struct SideMenuPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1_000, height: 800)
    private let menu = CGSize(width: 140, height: 60)

    @Test func opensBesideTheDropdownLevelWithTheRow() {
        let dropdown = CGRect(x: 400, y: 200, width: 320, height: 500)
        let row = CGRect(x: 410, y: 500, width: 300, height: 22)
        let frame = SideMenuPlacement.frame(menu: menu, row: row, dropdown: dropdown, screen: screen)
        #expect(frame.minX == dropdown.maxX + SideMenuPlacement.gap)
        // Top-aligned with the row, less the menu's own inset so the first item lines up.
        #expect(frame.maxY == row.maxY + SideMenuPlacement.inset)
        #expect(frame.size == menu)
    }

    @Test func flipsToTheLeftWhenTheRightSideHasNoRoom() {
        let dropdown = CGRect(x: 600, y: 200, width: 320, height: 500)
        let row = CGRect(x: 610, y: 500, width: 300, height: 22)
        let frame = SideMenuPlacement.frame(menu: menu, row: row, dropdown: dropdown, screen: screen)
        #expect(frame.maxX == dropdown.minX - SideMenuPlacement.gap)
    }

    @Test func staysOnScreenVertically() {
        let dropdown = CGRect(x: 400, y: 0, width: 320, height: 500)
        let row = CGRect(x: 410, y: 10, width: 300, height: 22)
        let frame = SideMenuPlacement.frame(menu: menu, row: row, dropdown: dropdown, screen: screen)
        #expect(frame.minY >= screen.minY)
    }
}
