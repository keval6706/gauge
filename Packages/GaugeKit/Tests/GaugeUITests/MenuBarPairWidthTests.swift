import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Pins the stacked pair's steady rate column: as wide as the widest reserved text, wider
/// only for a rate that doesn't fit, with both rates right-aligned in it.
@Suite @MainActor struct MenuBarPairWidthTests {
    private static let reserved = ["999 kB/s", "99.9 MB/s", "999 B/s"]

    private func label(down: String?, up: String?, reserved: [String] = Self.reserved) -> MenuBarLabel {
        let pair = MenuBarPair(
            top: .init(symbol: "arrow.down", label: "Download", valueText: down, fraction: 0.5),
            bottom: .init(symbol: "arrow.up", label: "Upload", valueText: up, fraction: 0.1),
            reservedValueTexts: reserved)
        return MenuBarLabel(
            item: .fixture(),
            reading: MenuBarReading(valueText: down, fraction: 0.5, warningValue: nil, pair: pair),
            options: MenuBarOptions(style: .value, showValue: true, warningEnabled: false, warningThreshold: 1))
    }

    private func width(_ view: some View) -> CGFloat {
        NSHostingView(rootView: view.fixedSize()).fittingSize.width
    }

    @Test func widthIsSteadyForRatesThatFit() {
        let widths = ["5 B/s", "12 kB/s", "999 kB/s", "99.9 MB/s"].map { width(label(down: $0, up: "0 kB/s")) }
        #expect(widths.allSatisfy { $0 == widths[0] }, "\(widths)")
        #expect(width(label(down: nil, up: nil)) == widths[0])
    }

    @Test func widthIsTheArrowGapAndWidestReservedText() {
        let arrow = width(MenuBarLabel.pairSymbol("arrow.down"))
        let widest = Self.reserved.map { width(Text(verbatim: $0).font(MenuBarLabel.pairFont)) }.max() ?? 0
        let total = width(label(down: "12 kB/s", up: "1 kB/s"))
        #expect(abs(total - (arrow + MenuBarLabel.pairSymbolSpacing + widest)) < 0.5, "\(total)")
    }

    @Test(arguments: ["123.4 MB/s", "12.34 GB/s"])
    func growsOnlyForRatesThatDoNotFit(rate: String) {
        let steady = width(label(down: "99.9 MB/s", up: "0 kB/s"))
        #expect(width(label(down: rate, up: "0 kB/s")) > steady)
        #expect(width(label(down: "0 kB/s", up: rate)) > steady)
    }

    @Test func withoutReservedTextsThePairSizesToItsContent() {
        #expect(width(label(down: "1 kB/s", up: "1 kB/s", reserved: [])) < width(label(down: "1 kB/s", up: "1 kB/s")))
    }

    /// Right-aligned: both lines end at the same column whatever their lengths.
    @Test func ratesAreRightAligned() throws {
        let renderer = ImageRenderer(content: label(down: "1 kB/s", up: "99.9 MB/s").fixedSize())
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        func lastInkColumn(rows: Range<Int>) -> Int? {
            (0..<bitmap.pixelsWide).last { x in
                rows.contains { (bitmap.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.25 }
            }
        }
        let half = bitmap.pixelsHigh / 2
        let top = try #require(lastInkColumn(rows: 0..<half))
        let bottom = try #require(lastInkColumn(rows: half..<bitmap.pixelsHigh))
        #expect(abs(top - bottom) <= 1, "top \(top), bottom \(bottom)")
    }
}
