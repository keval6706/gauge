import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Pins the per-instance look: the standard appearance draws exactly as before, and each
/// option changes only what it should.
@Suite @MainActor struct MenuBarAppearanceRenderTests {
    private let reading = MenuBarReading(
        valueText: "42%", fraction: 0.42, history: [0.1, 0.5, 0.9, 0.3], historyRange: 0...1, warningValue: 0.42)

    private func options(_ style: MenuBarStyle, _ appearance: MenuBarAppearance = .standard, warning: Bool = false)
        -> MenuBarOptions
    {
        MenuBarOptions(
            style: style, showValue: true, warningEnabled: warning, warningThreshold: 0.1, appearance: appearance)
    }

    private func item() -> MenuBarItem {
        .fixture(
            warningRule: WarningRule(
                comparison: .above, range: 0...1, step: 0.1, defaultThreshold: 0.1, defaultEnabled: true),
            reading: reading)
    }

    private func label(_ options: MenuBarOptions) -> some View {
        MenuBarLabel(item: item(), reading: reading, options: options).fixedSize()
    }

    private func width(_ options: MenuBarOptions) -> CGFloat {
        NSHostingView(rootView: label(options)).fittingSize.width
    }

    private func pixels(_ options: MenuBarOptions) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: label(options))
        renderer.scale = 2
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// Whether any drawn pixel is mostly `channel` (0 red, 1 green, 2 blue).
    private func hasInk(_ bitmap: NSBitmapImageRep, dominant channel: Int) -> Bool {
        for x in 0..<bitmap.pixelsWide {
            for y in 0..<bitmap.pixelsHigh {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.5
                else { continue }
                let components = [color.redComponent, color.greenComponent, color.blueComponent]
                let others = components.enumerated().filter { $0.offset != channel }.map(\.element)
                if components[channel] > 0.6, others.allSatisfy({ $0 < 0.4 }) { return true }
            }
        }
        return false
    }

    @Test func defaultOptionsAreTheStandardAppearance() {
        let plain = MenuBarOptions(style: .graph, showValue: true, warningEnabled: false, warningThreshold: 0)
        #expect(plain.appearance == .standard)
    }

    @Test func graphWidthsAreNarrowerAndWiderThanToday() {
        #expect(MenuBarLabel.sparklineWidth(.regular) == 34)
        #expect(HistoryBars.barCount(for: .regular) == HistoryBars.barCount)
        for style in [MenuBarStyle.graph, .histogram] {
            let narrow = width(options(style, MenuBarAppearance(graphWidth: .narrow)))
            let regular = width(options(style))
            let wide = width(options(style, MenuBarAppearance(graphWidth: .wide)))
            #expect(narrow < regular && regular < wide, "\(style)")
        }
    }

    /// Graph width is for graphs only: a ring keeps its size.
    @Test func graphWidthLeavesOtherMetersAlone() {
        #expect(width(options(.ring, MenuBarAppearance(graphWidth: .wide))) == width(options(.ring)))
    }

    @Test(arguments: [MenuBarStyle.value, .labelValue])
    func smallTextIsNarrower(style: MenuBarStyle) {
        #expect(width(options(style, MenuBarAppearance(textSize: .small))) < width(options(style)))
    }

    @Test func heavierWeightIsWider() {
        #expect(width(options(.value, MenuBarAppearance(textWeight: .semibold))) > width(options(.value)))
    }

    @Test func customColourIsDrawn() throws {
        let blue = MenuBarAppearance(color: RGBAColor(red: 0, green: 0, blue: 1))
        #expect(try !hasInk(pixels(options(.value)), dominant: 2))
        #expect(try hasInk(pixels(options(.value, blue)), dominant: 2))
        #expect(try hasInk(pixels(options(.ring, blue)), dominant: 2))
    }

    /// Red still wins when the item warns.
    @Test func warningRedBeatsTheCustomColour() throws {
        let blue = MenuBarAppearance(color: RGBAColor(red: 0, green: 0, blue: 1))
        let warning = try pixels(options(.ring, blue, warning: true))
        #expect(hasInk(warning, dominant: 0))
    }
}
