import Foundation
import Testing

@testable import NetworkFeature

@Suite struct RateFormatTests {
    private let en = Locale(identifier: "en_US")

    @Test func ratesFormatInKilobytesAndUp() {
        #expect(RateFormat.rate(0, locale: en) == "0 kB/s")
        #expect(RateFormat.rate(400, locale: en) == "0 kB/s")
        #expect(RateFormat.rate(12_345, locale: en) == "12 kB/s")
        #expect(RateFormat.rate(99_900_000, locale: en) == "99.9 MB/s")
        #expect(RateFormat.rate(1_234_567_890, locale: en) == "1.23 GB/s")
        #expect(RateFormat.rate(.nan, locale: en) == "—")
        #expect(RateFormat.total(3_000_000, locale: en) == "3 MB")
    }

    /// At most three significant digits below 1 MB/s, so the text keeps one width.
    @Test(arguments: [
        (1_000.0, "1.0 kB/s"), (1_234, "1.2 kB/s"), (9_949, "9.9 kB/s"), (9_950, "10 kB/s"),
        (12_345, "12 kB/s"), (123_456, "123 kB/s"), (999_499, "999 kB/s"), (999_500, "1 MB/s"),
        (1_023_000, "1 MB/s"),
    ])
    func kilobyteRatesKeepThreeDigits(rate: Double, text: String) {
        #expect(RateFormat.rate(rate, locale: en) == text)
    }

    @Test func megabyteRatesKeepOneDecimal() {
        #expect(RateFormat.rate(12_345_678, locale: en) == "12.3 MB/s")
        #expect(RateFormat.rate(123_456_789, locale: en) == "123.5 MB/s")
    }

    @Test func steadyWidthTextsAreTheWidestUsualRates() {
        #expect(RateFormat.steadyWidthTexts(locale: en) == ["999 kB/s", "99.9 MB/s"])
    }

    @Test func negativeRatesShowAsZero() {
        #expect(RateFormat.rate(-5, locale: en) == "0 kB/s")
    }

    @Test func theStandardOptionsKeepTodaysFormat() {
        for rate in [0.0, 1_234, 12_345, 999_500, 12_345_678, 1_234_567_890] {
            #expect(RateFormat.rate(rate, options: .standard, locale: en) == RateFormat.rate(rate, locale: en))
        }
    }

    @Test func kilobytesAlwaysInKilobytes() {
        let options = RateFormatOptions(unit: .kilobytes, decimals: nil)
        #expect(RateFormat.rate(1_234, options: options, locale: en) == "1.2 kB/s")
        #expect(RateFormat.rate(12_345_678, options: options, locale: en) == "12,346 kB/s")
        let two = RateFormatOptions(unit: .kilobytes, decimals: 2)
        #expect(RateFormat.rate(1_234, options: two, locale: en) == "1.23 kB/s")
    }

    @Test func megabytesAlwaysInMegabytes() {
        let options = RateFormatOptions(unit: .megabytes, decimals: nil)
        #expect(RateFormat.rate(12_345, options: options, locale: en) == "0.0 MB/s")
        #expect(RateFormat.rate(12_345_678, options: options, locale: en) == "12 MB/s")
        let two = RateFormatOptions(unit: .megabytes, decimals: 2)
        #expect(RateFormat.rate(12_345_678, options: two, locale: en) == "12.35 MB/s")
    }

    @Test func automaticUnitsWithChosenDecimals() {
        let none = RateFormatOptions(unit: .automatic, decimals: 0)
        #expect(RateFormat.rate(1_234, options: none, locale: en) == "1 kB/s")
        #expect(RateFormat.rate(12_345_678, options: none, locale: en) == "12 MB/s")
        let two = RateFormatOptions(unit: .automatic, decimals: 2)
        #expect(RateFormat.rate(12_346, options: two, locale: en) == "12.35 kB/s")
        #expect(RateFormat.rate(999_999, options: two, locale: en) == "1.00 MB/s")
        #expect(RateFormat.rate(1_234_567_890, options: two, locale: en) == "1.23 GB/s")
        #expect(RateFormat.rate(.infinity, options: two, locale: en) == "—")
    }

    @Test func steadyWidthsFollowTheOptions() {
        let options = RateFormatOptions(unit: .megabytes, decimals: 2)
        #expect(RateFormat.steadyWidthTexts(options: options, locale: en) == ["1.00 MB/s", "99.90 MB/s"])
    }
}
