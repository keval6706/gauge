import Testing

@testable import GaugeCore

@Suite struct MenuBarAppearanceTests {
    @Test func standardAppearanceChangesNothing() {
        let standard = MenuBarAppearance.standard
        #expect(standard.color == nil)
        #expect(standard.graphWidth == .regular)
        #expect(standard.textSize == .regular)
        #expect(standard.textWeight == nil)
    }

    @Test func colourRoundTripsThroughHex() throws {
        let color = RGBAColor(red: 1, green: 0.5, blue: 0, alpha: 1)
        #expect(color.hex == "#FF8000FF")
        let decoded = try #require(RGBAColor(hex: color.hex))
        #expect(abs(decoded.green - 128.0 / 255) < 0.001)
        #expect(decoded.red == 1 && decoded.blue == 0 && decoded.alpha == 1)
    }

    @Test(arguments: ["", "#12345", "FF8000FF", "#GG8000FF", "#FF8000FF00"])
    func malformedHexIsRejected(hex: String) {
        #expect(RGBAColor(hex: hex) == nil)
    }

    @Test func componentsAreClampedWhenEncoded() {
        #expect(RGBAColor(red: 2, green: -1, blue: .nan, alpha: 0.5).hex == "#FF000080")
    }

    @Test func spacerWidthsAreNarrowRegularWide() {
        #expect(MenuBarSpacerWidth.allCases.map(\.points) == [8, 16, 24])
    }
}
