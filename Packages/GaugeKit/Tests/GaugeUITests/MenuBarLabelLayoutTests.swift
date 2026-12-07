import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Pins the label's typography and spacing: the value sits right after its symbol, the
/// width stays steady, and the slack for wider values goes at the trailing end.
@Suite @MainActor struct MenuBarLabelLayoutTests {
    private static let scale: CGFloat = 2

    private func reading(_ text: String?) -> MenuBarReading {
        MenuBarReading(valueText: text, fraction: 0.5, history: [0.1, 0.5], warningValue: nil)
    }

    private func pairReading(down: String, up: String) -> MenuBarReading {
        MenuBarReading(
            valueText: down, fraction: 0.5, warningValue: nil,
            pair: MenuBarPair(
                top: .init(symbol: "arrow.down", label: "Download", valueText: down, fraction: 0.5),
                bottom: .init(symbol: "arrow.up", label: "Upload", valueText: up, fraction: 0.1)))
    }

    private func label(
        _ reading: MenuBarReading, style: MenuBarStyle = .value, widest: String = "100%"
    ) -> MenuBarLabel {
        MenuBarLabel(
            item: .fixture(widestValueText: widest), reading: reading,
            options: MenuBarOptions(style: style, showValue: true, warningEnabled: false, warningThreshold: 1))
    }

    /// Which columns (in pixels at `scale`) hold any ink.
    private func inkColumns<V: View>(_ view: V) throws -> [Bool] {
        let renderer = ImageRenderer(content: view.fixedSize())
        renderer.scale = Self.scale
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        return (0..<bitmap.pixelsWide).map { x in
            (0..<bitmap.pixelsHigh).contains { y in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.25 }
        }
    }

    /// The empty space after the first run of ink (the symbol or meter), in points.
    private func gapAfterFirstInk(_ columns: [Bool]) -> CGFloat {
        guard let first = columns.firstIndex(of: true),
            let symbolEnd = columns[first...].firstIndex(of: false),
            let next = columns[symbolEnd...].firstIndex(of: true)
        else { return .infinity }
        return CGFloat(next - symbolEnd) / Self.scale
    }

    private func width<V: View>(_ view: V) -> CGFloat {
        NSHostingView(rootView: view.fixedSize()).fittingSize.width
    }

    @Test func symbolAndValueUseTheMenuBarFont() {
        #expect(MenuBarLabel.fontSize == NSFont.menuBarFont(ofSize: 0).pointSize)
    }

    /// "1%" and "100%" start with the same digit; leading-aligned, they match up to its end.
    @Test func valueIsLeadingAlignedAfterTheSymbol() throws {
        let short = try inkColumns(label(reading("1%")))
        let long = try inkColumns(label(reading("100%")))
        #expect(short.count == long.count)
        let firstDifference = try #require(short.indices.first { short[$0] != long[$0] })
        let textWidth = width(Text(verbatim: "100%").font(MenuBarLabel.valueFont))
        let textStart = CGFloat(short.count) / Self.scale - textWidth
        #expect(CGFloat(firstDifference) / Self.scale > textStart + 3, "differs at \(firstDifference)")
    }

    /// No extra space: symbol, the gap, then a slot exactly as wide as the widest value.
    @Test func widthIsSymbolGapAndWidestValue() {
        let symbol = width(MenuBarLabel.symbol("cpu"))
        let text = width(Text(verbatim: "100%").font(MenuBarLabel.valueFont))
        let total = width(label(reading("5%")))
        #expect(abs(total - (symbol + MenuBarLabel.symbolSpacing + text)) < 0.5, "\(total) vs \(symbol) + \(text)")
    }

    @Test func symbolToValueGapIsAboutFourPoints() throws {
        let gap = gapAfterFirstInk(try inkColumns(label(reading("80%"))))
        #expect(gap >= 3 && gap <= 6, "gap \(gap)")
    }

    @Test(arguments: [MenuBarStyle.ring, .bar, .graph])
    func meterToValueGapIsAboutFourPoints(style: MenuBarStyle) throws {
        let gap = gapAfterFirstInk(try inkColumns(label(reading("100%"), style: style)))
        #expect(gap >= 3 && gap <= 6, "\(style) gap \(gap)")
    }

    /// Each pair line reads "↓ 23 kB/s": the arrow sits right next to its rate.
    @Test func pairArrowSitsNextToItsRate() throws {
        let columns = try inkColumns(label(pairReading(down: "8 MB/s", up: "8 MB/s"), widest: "999.4 MB/s"))
        let gap = gapAfterFirstInk(columns)
        #expect(gap <= 3, "gap \(gap)")
    }

    @Test func pairRatesAreLeadingAligned() throws {
        let short = try inkColumns(label(pairReading(down: "1 kB/s", up: "1 kB/s"), widest: "999.4 MB/s"))
        let long = try inkColumns(label(pairReading(down: "1.5 MB/s", up: "1.5 MB/s"), widest: "999.4 MB/s"))
        #expect(short.count == long.count)
        let firstDifference = try #require(short.indices.first { short[$0] != long[$0] })
        let arrow = width(MenuBarLabel.pairSymbol("arrow.down"))
        #expect(CGFloat(firstDifference) / Self.scale > arrow + 3, "differs at \(firstDifference)")
    }

    @Test func readingSymbolOverridesTheItemSymbol() throws {
        var withSymbol = reading("80%")
        withSymbol.symbolName = "battery.75percent"
        let plain = try inkColumns(label(reading("80%")))
        let overridden = try inkColumns(label(withSymbol))
        #expect(plain != overridden)
    }
}
