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

    @Test func negativeRatesShowAsZero() {
        #expect(RateFormat.rate(-5, locale: en) == "0 kB/s")
    }
}
