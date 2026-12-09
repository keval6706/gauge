import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Pins the label's typography and spacing: the value sits right after its symbol and the
/// label is exactly as wide as what it shows, with no reserved slack.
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

    private func label(_ reading: MenuBarReading, style: MenuBarStyle = .value) -> MenuBarLabel {
        MenuBarLabel(
            item: .fixture(), reading: reading,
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

    /// The empty space after the `run`th run of ink (0 is the first), in points.
    private func gap(afterInkRun run: Int, _ columns: [Bool]) -> CGFloat {
        var start = 0
        for _ in 0...run {
            guard let ink = columns[start...].firstIndex(of: true),
                let end = columns[ink...].firstIndex(of: false)
            else { return .infinity }
            start = end
        }
        guard let next = columns[start...].firstIndex(of: true) else { return .infinity }
        return CGFloat(next - start) / Self.scale
    }

    /// Histogram: the item's symbol, then the framed bars, then the value, each about 4 pt
    /// apart like the Symbol & Value style.
    @Test func histogramGapsAreAboutFourPoints() throws {
        let columns = try inkColumns(label(reading("100%"), style: .histogram))
        let symbolGap = gap(afterInkRun: 0, columns)
        let valueGap = gap(afterInkRun: 1, columns)
        #expect(symbolGap >= 3 && symbolGap <= 6, "symbol gap \(symbolGap)")
        #expect(valueGap >= 3 && valueGap <= 6, "value gap \(valueGap)")
    }

    /// Histogram leads with the item's symbol, so a reading's own symbol replaces it there too.
    @Test func histogramDrawsTheReadingSymbol() throws {
        var withSymbol = reading("80%")
        withSymbol.symbolName = "battery.75percent"
        let plain = try inkColumns(label(reading("80%"), style: .histogram))
        let overridden = try inkColumns(label(withSymbol, style: .histogram))
        #expect(plain != overridden)
    }

    /// The symbol is set exactly as in Symbol & Value: same size, so the same width.
    @Test func histogramSymbolMatchesTheValueStyleSymbol() throws {
        let histogram = try inkColumns(label(reading("80%"), style: .histogram))
        let value = try inkColumns(label(reading("80%")))
        let firstRun = { (columns: [Bool]) -> Int in
            guard let start = columns.firstIndex(of: true) else { return 0 }
            return (columns[start...].firstIndex(of: false) ?? columns.count) - start
        }
        #expect(firstRun(histogram) == firstRun(value))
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

    private func textWidth(_ text: String, _ font: Font) -> CGFloat {
        width(Text(verbatim: text).font(font).monospacedDigit())
    }

    /// No slack: the symbol, the gap, then the value's own text.
    @Test(arguments: ["5%", "47%", "100%", "—"])
    func widthIsSymbolGapAndValue(value: String) {
        let symbol = width(MenuBarLabel.symbol("cpu"))
        let text = textWidth(value, MenuBarLabel.valueFont)
        let total = width(label(reading(value == "—" ? nil : value)))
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
        let columns = try inkColumns(label(pairReading(down: "8 MB/s", up: "8 MB/s")))
        let gap = gapAfterFirstInk(columns)
        #expect(gap <= 3, "gap \(gap)")
    }

    /// Each line is its arrow and rate; the wider line sets the width, with no slack.
    @Test func pairWidthIsArrowGapAndWiderRate() {
        let arrow = width(MenuBarLabel.pairSymbol("arrow.down"))
        let rate = textWidth("1.5 MB/s", MenuBarLabel.pairFont)
        let total = width(label(pairReading(down: "1 kB/s", up: "1.5 MB/s")))
        #expect(abs(total - (arrow + MenuBarLabel.pairSymbolSpacing + rate)) < 0.5, "\(total)")
    }

    @Test func readingSymbolOverridesTheItemSymbol() throws {
        var withSymbol = reading("80%")
        withSymbol.symbolName = "battery.75percent"
        let plain = try inkColumns(label(reading("80%")))
        let overridden = try inkColumns(label(withSymbol))
        #expect(plain != overridden)
    }
}
