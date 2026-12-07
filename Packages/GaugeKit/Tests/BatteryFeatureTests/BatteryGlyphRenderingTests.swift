import AppKit
import GaugeCore
import GaugeUI
import SwiftUI
import Testing

@testable import BatteryFeature

/// Renders the battery glyph as the menu bar draws it: the overlay keeps the symbol's size and
/// baseline, stays inside the body, and is legible on an empty and a full battery.
@Suite @MainActor struct BatteryGlyphRenderingTests {
    private static let scale: CGFloat = 4

    private func label(level: Double, isOnACPower: Bool, isCharging: Bool) -> some View {
        let glyph = BatteryGlyph.for(level: level, isOnACPower: isOnACPower, isCharging: isCharging)
        let monitor = BatteryMonitor(reader: FakeBatteryReader([]))
        let reading = MenuBarReading(
            valueText: "80%", fraction: level, warningValue: nil, symbolName: glyph.levelSymbol,
            symbolOverlay: glyph.menuBarOverlay)
        return MenuBarLabel(
            item: monitor.menuBarItems[0], reading: reading,
            options: MenuBarOptions(style: .value, showValue: true, warningEnabled: false, warningThreshold: 1)
        )
        .fixedSize()
    }

    private func bitmap(_ view: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        renderer.scale = Self.scale
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func isInk(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
        (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
    }

    /// Pixels in the middle half of the battery body, where the overlay sits.
    private func bodyCentre(_ bitmap: NSBitmapImageRep) -> [(Int, Int)] {
        let symbolWidth = 22 * Self.scale
        let symbolHeight = CGFloat(bitmap.pixelsHigh)
        let region = BatteryGlyph.bodyRegion
        let xs = Int(region.minX * symbolWidth + region.width * symbolWidth / 4)
        let xe = Int(region.maxX * symbolWidth - region.width * symbolWidth / 4)
        let top = (symbolHeight - 11.25 * Self.scale) / 2
        let ys = Int(top + (region.minY + region.height / 4) * 11.25 * Self.scale)
        let ye = Int(top + (region.maxY - region.height / 4) * 11.25 * Self.scale)
        return (xs..<xe).flatMap { x in (ys..<ye).map { (x, $0) } }
    }

    @Test(arguments: [(true, true), (true, false)])
    func overlayKeepsTheLabelsSizeAndBaseline(onAC: Bool, charging: Bool) {
        let plain = NSHostingView(rootView: label(level: 0.5, isOnACPower: false, isCharging: false))
        let badged = NSHostingView(rootView: label(level: 0.5, isOnACPower: onAC, isCharging: charging))
        #expect(plain.fittingSize == badged.fittingSize)
        #expect(plain.firstBaselineOffsetFromTop == badged.firstBaselineOffsetFromTop)
    }

    @Test(arguments: [(true, true), (true, false)])
    func overlayIsKnockedOutOfAFullBattery(onAC: Bool, charging: Bool) throws {
        let plain = try bitmap(label(level: 1, isOnACPower: false, isCharging: false))
        let badged = try bitmap(label(level: 1, isOnACPower: onAC, isCharging: charging))
        #expect(bodyCentre(plain).allSatisfy { isInk(plain, $0.0, $0.1) })
        #expect(bodyCentre(badged).contains { !isInk(badged, $0.0, $0.1) })
        #expect(bodyCentre(badged).contains { isInk(badged, $0.0, $0.1) })
    }

    @Test(arguments: [(true, true), (true, false)])
    func overlayIsDrawnInAnEmptyBattery(onAC: Bool, charging: Bool) throws {
        let plain = try bitmap(label(level: 0, isOnACPower: false, isCharging: false))
        let badged = try bitmap(label(level: 0, isOnACPower: onAC, isCharging: charging))
        #expect(!bodyCentre(plain).contains { isInk(plain, $0.0, $0.1) })
        #expect(bodyCentre(badged).contains { isInk(badged, $0.0, $0.1) })
    }

    @Test(arguments: [(true, true), (true, false)])
    func overlayLeavesTheTerminalAndValueAlone(onAC: Bool, charging: Bool) throws {
        let plain = try bitmap(label(level: 0, isOnACPower: false, isCharging: false))
        let badged = try bitmap(label(level: 0, isOnACPower: onAC, isCharging: charging))
        let bodyEnd = Int(BatteryGlyph.bodyRegion.maxX * 22 * Self.scale)
        for x in bodyEnd..<plain.pixelsWide {
            for y in 0..<plain.pixelsHigh {
                #expect(isInk(plain, x, y) == isInk(badged, x, y), "\(x), \(y)")
            }
        }
    }
}
