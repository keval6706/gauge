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

    @Test(arguments: [-3.0, 0, 37.5, 49.6, 100, 104.9])
    func temperaturePartsAgreeWithTheMenuBarText(_ celsius: Double) {
        for unit in TemperatureUnit.allCases {
            let parts = SensorFormat.temperatureParts(celsius: celsius, unit: unit, locale: locale)
            #expect(parts.value + parts.unit == Formatters.temperature(celsius: celsius, unit: unit, locale: locale))
        }
    }

    @Test func rpmFormatsWholeNumbers() {
        #expect(SensorFormat.rpm(1340.28, locale: locale) == "1,340 rpm")
        #expect(SensorFormat.rpm(.nan, locale: locale) == "—")
    }
}
