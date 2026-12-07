import Testing

@testable import GaugeCore

@Suite struct FormattersTests {
    @Test(arguments: [
        (0.0, "0%"), (0.424, "42%"), (0.995, "100%"), (1.7, "100%"), (-0.2, "0%"),
        (Double.nan, "—"),
    ])
    func percent(_ v: Double, _ s: String) {
        #expect(Formatters.percent(v) == s)
    }

    @Test func temperature() {
        #expect(Formatters.temperature(celsius: 49.6, unit: .celsius) == "50°")
        #expect(Formatters.temperature(celsius: 100, unit: .fahrenheit) == "212°")
    }

    @Test(arguments: [
        (0.0, "0 B/s"), (512.0, "512 B/s"), (18_400.0, "18 KB/s"),
        (2_500_000.0, "2.5 MB/s"), (3_200_000_000.0, "3.2 GB/s"),
    ])
    func rate(_ v: Double, _ s: String) {
        #expect(Formatters.bytesPerSecond(v) == s)
    }

    @Test func extremeValuesShowDash() {
        #expect(Formatters.temperature(celsius: 1e30, unit: .celsius) == "—")
        #expect(Formatters.temperature(celsius: 1e30, unit: .fahrenheit) == "—")
        #expect(Formatters.bytesPerSecond(1e30) == "—")
    }

    @Test(arguments: [
        (9_960.0, "10 KB/s"), (999_999.0, "1.0 MB/s"), (999.6, "1.0 KB/s"),
        (-5.0, "0 B/s"), (999_900.0, "1.0 MB/s"), (999_940_000.0, "1.0 GB/s"),
        (999.4, "999 B/s"),
    ])
    func rateBoundaries(_ v: Double, _ s: String) {
        #expect(Formatters.bytesPerSecond(v) == s)
    }
}
