import AppKit
import Testing

@testable import GaugeUI

/// Pure geometry: no windows.
@Suite struct HoverPopoverPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1_000, height: 800)

    @Test func prefersTheRightWhenThereIsRoom() {
        let dropdown = CGRect(x: 400, y: 200, width: 320, height: 500)
        #expect(HoverPopoverPlacement.edge(width: 120, dropdown: dropdown, screen: screen, prefers: .right) == .maxX)
    }

    @Test func fallsBackToTheLeftWhenTheRightHasNoRoom() {
        let dropdown = CGRect(x: 600, y: 200, width: 320, height: 500)
        #expect(HoverPopoverPlacement.edge(width: 120, dropdown: dropdown, screen: screen, prefers: .right) == .minX)
    }

    @Test func prefersTheLeftWhenThereIsRoom() {
        let dropdown = CGRect(x: 600, y: 200, width: 320, height: 500)
        #expect(HoverPopoverPlacement.edge(width: 460, dropdown: dropdown, screen: screen, prefers: .left) == .minX)
    }

    @Test func fallsBackToTheRightWhenTheLeftHasNoRoom() {
        let dropdown = CGRect(x: 300, y: 200, width: 320, height: 500)
        #expect(HoverPopoverPlacement.edge(width: 460, dropdown: dropdown, screen: screen, prefers: .left) == .maxX)
    }

    /// The popover points at the anchor's height across the whole dropdown, so its arrow
    /// lands on the dropdown's edge, level with the anchor's centre.
    @Test func pointsAtTheDropdownsEdgeLevelWithTheAnchor() {
        let content = CGRect(x: 0, y: 0, width: 320, height: 600)
        let anchor = CGRect(x: 21, y: 334, width: 278, height: 16)
        let rect = HoverPopoverPlacement.positioningRect(anchor: anchor, content: content)
        #expect(rect.minX == content.minX && rect.maxX == content.maxX)
        #expect(rect.midY == anchor.midY && rect.height == anchor.height)
    }
}
