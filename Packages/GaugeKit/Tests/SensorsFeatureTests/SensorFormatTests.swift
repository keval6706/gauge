import Foundation
import GaugeCore
import Testing

@testable import SensorsFeature

@Suite struct SensorFormatTests {
    private let locale = Locale(identifier: "en_US")

    @Test func temperaturePartsSplitValueAndUnit() {
        let celsius = SensorFormat.temperatureParts(celsius: 52.4, unit: .celsius, locale: locale)
        #expect(celsius.value == "52")
        #expect(celsius.unit == "°C")
        let fahrenheit = SensorFormat.temperatureParts(celsius: 100, unit: .fahrenheit, locale: locale)
        #expect(fahrenheit.value == "212")
        #expect(fahrenheit.unit == "°F")
    }

    @Test func rpmFormatsWholeNumbers() {
        #expect(SensorFormat.rpm(1340.28, locale: locale) == "1,340 rpm")
        #expect(SensorFormat.rpm(.nan, locale: locale) == "—")
    }
}
