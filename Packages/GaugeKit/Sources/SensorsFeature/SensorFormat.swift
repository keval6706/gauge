import Foundation
import GaugeCore

/// Formats sensor values for the dropdown.
enum SensorFormat {
    private static let placeholder = "—"

    /// A Celsius reading converted to `unit` and split into a whole-number value and the
    /// unit symbol, for the dropdown header: (52.4, .celsius) gives ("52", "°C").
    /// A non-finite reading gives "—" as the value.
    static func temperatureParts(
        celsius: Double, unit: TemperatureUnit, locale: Locale = .autoupdatingCurrent
    ) -> (value: String, unit: String) {
        let target = foundationUnit(unit)
        guard celsius.isFinite else { return (placeholder, target.symbol) }
        let converted = Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: target)
        return (converted.value.formatted(.number.precision(.fractionLength(0)).locale(locale)), target.symbol)
    }

    /// A fan speed in whole rpm, for example "1,340 rpm"; non-finite input gives "—".
    static func rpm(_ rpm: Double, locale: Locale = .autoupdatingCurrent) -> String {
        guard rpm.isFinite else { return placeholder }
        let number = rpm.formatted(.number.precision(.fractionLength(0)).locale(locale))
        return String(localized: "\(number) rpm", bundle: .module, locale: locale)
    }

    private static func foundationUnit(_ unit: TemperatureUnit) -> UnitTemperature {
        switch unit {
        case .celsius: .celsius
        case .fahrenheit: .fahrenheit
        }
    }
}
