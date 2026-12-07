import AppKit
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

    @Test func sitsAgainstTheDropdownWithoutCoveringIt() {
        #expect((0...2).contains(SideMenuPlacement.gap))
        let row = CGRect(x: 410, y: 500, width: 300, height: 22)
        for dropdownX in [400.0, 600.0] {
            let dropdown = CGRect(x: dropdownX, y: 200, width: 320, height: 500)
            let frame = SideMenuPlacement.frame(menu: menu, row: row, dropdown: dropdown, screen: screen)
            #expect(!frame.intersects(dropdown))
            #expect(frame.minX >= screen.minX && frame.maxX <= screen.maxX)
        }
    }

    /// The bubble is the window's content view, not the window (whose frame includes the
    /// popover's shadow and arrow), nor the hovered row.
    @MainActor @Test func measuresTheVisibleBubbleNotTheWindow() {
        let window = NSWindow(
            contentRect: CGRect(x: 100, y: 100, width: 320, height: 400),
            styleMask: [.titled], backing: .buffered, defer: true)
        let row = NSView(frame: CGRect(x: 10, y: 50, width: 200, height: 20))
        window.contentView?.addSubview(row)
        let bubble = SideMenuPlacement.visibleFrame(of: window)
        #expect(bubble == window.contentRect(forFrameRect: window.frame))
        #expect(bubble != window.frame)
        #expect(bubble.width == 320)
    }
}
