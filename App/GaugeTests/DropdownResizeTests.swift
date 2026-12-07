import AppKit
import Testing

@testable import Gauge

/// Pins the dropdown's resize: the same ease-in-out curve as SwiftUI's `.easeInOut`, so the
/// popover's height moves with the content's own animation.
struct DropdownResizeTests {
    @Test func easeInOutStartsAndEndsAtRestAndIsSymmetric() {
        #expect(DropdownResize.easeInOut(0) == 0)
        #expect(DropdownResize.easeInOut(1) == 1)
        #expect(abs(DropdownResize.easeInOut(0.5) - 0.5) < 0.001)
        #expect(abs(DropdownResize.easeInOut(0.25) + DropdownResize.easeInOut(0.75) - 1) < 0.001)
        // Slow at both ends: well behind linear early on, well ahead late.
        #expect(DropdownResize.easeInOut(0.1) < 0.05)
        #expect(DropdownResize.easeInOut(0.9) > 0.95)
    }

    @Test func easeInOutNeverGoesBackwards() {
        let values = stride(from: 0.0, through: 1.0, by: 0.01).map(DropdownResize.easeInOut)
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test func sizeMovesFromStartToTargetOverTheDuration() {
        let resize = DropdownResize(
            from: NSSize(width: 320, height: 500), to: NSSize(width: 320, height: 900), startTime: 10)
        #expect(resize.size(at: 10) == NSSize(width: 320, height: 500))
        #expect(resize.size(at: 10 + DropdownResize.duration / 2).height == 700)
        #expect(resize.size(at: 10 + DropdownResize.duration) == NSSize(width: 320, height: 900))
        #expect(resize.size(at: 20) == NSSize(width: 320, height: 900))
        #expect(!resize.isFinished(at: 10 + DropdownResize.duration / 2))
        #expect(resize.isFinished(at: 10 + DropdownResize.duration))
    }

    @Test func shrinkingMirrorsGrowing() {
        let short = NSSize(width: 320, height: 500)
        let tall = NSSize(width: 320, height: 900)
        let grow = DropdownResize(from: short, to: tall, startTime: 0)
        let shrink = DropdownResize(from: tall, to: short, startTime: 0)
        let time = DropdownResize.duration * 0.3
        #expect(abs(grow.size(at: time).height - 500 + shrink.size(at: time).height - 900) < 0.001)
    }
}
