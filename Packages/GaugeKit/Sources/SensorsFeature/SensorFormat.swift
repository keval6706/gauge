import Foundation
import GaugeCore

/// Formats sensor values for the dropdown.
enum SensorFormat {
    /// What a missing or non-finite value shows.
    static let placeholder = "—"

    /// A Celsius reading converted to `unit` and split into a whole-number value and the
    /// unit symbol, for the dropdown header: (52.4, .celsius) gives ("52", "°C"). It uses
    /// ``Formatters/convert(celsius:to:)``, the same conversion as the menu bar text.
    /// A non-finite reading gives "—" as the value.
    static func temperatureParts(
        celsius: Double, unit: TemperatureUnit, locale: Locale = .autoupdatingCurrent
    ) -> (value: String, unit: String) {
        guard celsius.isFinite else { return (placeholder, unit.symbol) }
        let converted = Formatters.convert(celsius: celsius, to: unit)
        return (converted.formatted(.number.precision(.fractionLength(0)).locale(locale)), unit.symbol)
    }

    /// A fan speed in whole rpm, for example "1,340 rpm"; non-finite input gives "—".
    static func rpm(_ rpm: Double, locale: Locale = .autoupdatingCurrent) -> String {
        guard rpm.isFinite else { return placeholder }
        let number = rpmNumber(rpm, locale: locale)
        return String(localized: "\(number) rpm", bundle: .module, locale: locale)
    }

    /// A fan speed split into a whole-number value and the unit, for the Fans dropdown
    /// header: 1505 gives ("1,505", "rpm"). Non-finite input gives "—" as the value.
    static func rpmParts(_ rpm: Double, locale: Locale = .autoupdatingCurrent) -> (value: String, unit: String) {
        let unit = String(localized: "rpm", bundle: .module, locale: locale)
        guard rpm.isFinite else { return (placeholder, unit) }
        return (rpmNumber(rpm, locale: locale), unit)
    }

    /// A fan speed as a whole number without its unit, for example "1,505"; non-finite gives "—".
    static func rpmNumber(_ rpm: Double, locale: Locale = .autoupdatingCurrent) -> String {
        guard rpm.isFinite else { return placeholder }
        return rpm.formatted(.number.precision(.fractionLength(0)).locale(locale))
    }
}
