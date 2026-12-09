import CoreGraphics
import Testing

@testable import Gauge

/// Pins how the Menu Bar Items editor reads a drag: which tile it picks up, and what letting
/// go does. The drag is tracked by the editor itself, so hiding the dragged Shown tile can't
/// cancel it.
struct MenuBarItemsDragTests {
    private let shownStrip = CGRect(x: 0, y: 0, width: 400, height: 40)
    private let available = CGRect(x: 0, y: 80, width: 400, height: 200)
    private let shownFrames = [CGRect(x: 8, y: 4, width: 60, height: 32), CGRect(x: 76, y: 4, width: 60, height: 32)]

    private func outcome(_ kind: MenuBarItemsDrag.Kind, at point: CGPoint) -> MenuBarItemsDrag.Outcome {
        MenuBarItemsDrag.outcome(
            of: kind, at: point, shownStrip: shownStrip, slop: 10, shownFrames: shownFrames)
    }

    @Test("A press on a tile picks that tile up; a press between tiles picks up nothing")
    func picksTheTileUnderThePointer() {
        let tiles = [
            ("shown:cpu", CGRect(x: 8, y: 4, width: 60, height: 32)),
            ("available:cpu.graph", CGRect(x: 8, y: 90, width: 60, height: 32)),
        ]
        #expect(MenuBarItemsDrag.tile(at: CGPoint(x: 20, y: 10), in: tiles) == "shown:cpu")
        #expect(MenuBarItemsDrag.tile(at: CGPoint(x: 30, y: 100), in: tiles) == "available:cpu.graph")
        #expect(MenuBarItemsDrag.tile(at: CGPoint(x: 300, y: 60), in: tiles) == nil)
    }

    @Test("A Shown item let go on Shown moves to where it was dropped")
    func shownItemDroppedOnShownMoves() {
        #expect(outcome(.shownItem, at: CGPoint(x: 200, y: 20)) == .move(index: 2))
        #expect(outcome(.shownItem, at: CGPoint(x: 0, y: 20)) == .move(index: 0))
    }

    @Test("A Shown item let go on Available, or anywhere off Shown, is removed")
    func shownItemDroppedOffShownIsRemoved() {
        #expect(outcome(.shownItem, at: CGPoint(x: 100, y: available.midY)) == .remove)
        #expect(outcome(.shownItem, at: CGPoint(x: 600, y: 600)) == .remove)
    }

    @Test("A style let go on Shown is added there; let go elsewhere it does nothing")
    func styleDrops() {
        #expect(outcome(.availableStyle, at: CGPoint(x: 70, y: 20)) == .add(index: 1))
        #expect(outcome(.availableStyle, at: CGPoint(x: 100, y: available.midY)) == .nothing)
    }

    @Test("Just outside Shown still counts as Shown")
    func slopAroundShown() {
        #expect(outcome(.shownItem, at: CGPoint(x: 200, y: 45)) == .move(index: 2))
        #expect(outcome(.shownItem, at: CGPoint(x: 200, y: 55)) == .remove)
    }
}
