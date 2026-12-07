import Foundation
import Testing

@testable import GaugeCore

@Suite struct FormattersTests {
    private static let us = Locale(identifier: "en_US")

    @Test(arguments: [
        (0.0, "0%"), (0.424, "42%"), (0.995, "100%"), (1.7, "100%"), (-0.2, "0%"),
        (Double.nan, "—"), (Double.infinity, "—"),
    ])
    func percent(_ v: Double, _ s: String) {
        #expect(Formatters.percent(v, locale: Self.us) == s)
    }

    @Test func temperature() {
        #expect(Formatters.temperature(celsius: 49.6, unit: .celsius, locale: Self.us) == "50°C")
        #expect(Formatters.temperature(celsius: 51, unit: .celsius, locale: Self.us) == "51°C")
        #expect(Formatters.temperature(celsius: 100, unit: .fahrenheit, locale: Self.us) == "212°F")
        #expect(Formatters.temperature(celsius: .nan, unit: .celsius, locale: Self.us) == "—")
    }

    @Test(arguments: [(52.4, TemperatureUnit.celsius, 52.4), (100, .fahrenheit, 212), (-40, .fahrenheit, -40)])
    func temperatureConversion(_ celsius: Double, _ unit: TemperatureUnit, _ expected: Double) {
        #expect(abs(Formatters.convert(celsius: celsius, to: unit) - expected) < 1e-9)
    }

    @Test(arguments: [
        (0.0, "0 bytes/s"), (512.0, "512 bytes/s"), (18_400.0, "18 kB/s"),
        (999_900.0, "1 MB/s"), (2_500_000.0, "2.5 MB/s"), (-5.0, "0 bytes/s"),
        (1e30, "—"), (Double.nan, "—"),
    ])
    func rate(_ v: Double, _ s: String) {
        #expect(Formatters.bytesPerSecond(v, locale: Self.us) == s)
    }

    @Test func bytesFormatsMemoryInBinaryUnits() {
        #expect(Formatters.bytes(16 << 30, style: .memory, locale: Self.us) == "16 GB")
    }

    @Test func bytesFormatsFilesInDecimalUnits() {
        #expect(Formatters.bytes(494_000_000_000, locale: Self.us) == "494 GB")
        #expect(Formatters.bytes(-1, locale: Self.us) == Formatters.bytes(0, locale: Self.us))
        #expect(Formatters.bytes(-1) == Formatters.bytes(0))
    }
}
