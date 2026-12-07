import Foundation
import SystemKit

/// The power figure in the Power tile: its row label and formatted value.
struct BatteryRate: Equatable {
    /// "Charging", "Discharging" or "Battery Power", already localized.
    let label: String
    /// The power in watts without a sign, for example "12.3 W", or "—" when unknown.
    let value: String
}

/// The Battery dropdown's text, kept pure so tests can check it without rendering views.
enum BatteryText {
    /// Below this many watts either way the battery counts as idle.
    static let idleWatts = 0.05
    private static let placeholder = "—"

    /// The header's context line, for example "Charging · Full in 38 min".
    static func context(state: ChargingState, minutes: Int?) -> String {
        switch state {
        case .charging:
            guard let minutes else { return String(localized: "Charging", bundle: .module) }
            return String(localized: "Charging · Full in \(duration(minutes: minutes))", bundle: .module)
        case .discharging:
            guard let minutes else { return String(localized: "On Battery · Calculating…", bundle: .module) }
            return String(localized: "On Battery · \(duration(minutes: minutes)) left", bundle: .module)
        case .notCharging:
            return String(localized: "Plugged In · Not Charging", bundle: .module)
        case .charged:
            return String(localized: "Plugged In · Fully Charged", bundle: .module)
        }
    }

    /// A time estimate in hours and minutes, for example "38 min" or "3 hr, 12 min".
    static func duration(minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// The condition in System Settings' terms.
    static func condition(_ condition: BatteryCondition) -> String {
        switch condition {
        case .normal: String(localized: "Normal", bundle: .module)
        case .serviceRecommended: String(localized: "Service Recommended", bundle: .module)
        }
    }

    /// The rate row: label from the direction of flow, value in watts.
    static func rate(watts: Double?) -> BatteryRate {
        let label = String(localized: rateLabel(watts: watts))
        guard let watts else { return BatteryRate(label: label, value: placeholder) }
        return BatteryRate(label: label, value: abs(watts) < idleWatts ? power(0) : power(abs(watts)))
    }

    /// The rate row's label: "Charging" into the battery, "Discharging" out of it,
    /// "Battery Power" when idle or unknown.
    static func rateLabel(watts: Double?) -> LocalizedStringResource {
        guard let watts, abs(watts) >= idleWatts else {
            return LocalizedStringResource("Battery Power", bundle: .batteryFeature)
        }
        return watts > 0
            ? LocalizedStringResource("Charging", bundle: .batteryFeature)
            : LocalizedStringResource("Discharging", bundle: .batteryFeature)
    }

    /// The adapter's name, else its wattage, else "Not Connected".
    static func adapter(_ adapter: PowerAdapterDetails?) -> String {
        guard let adapter else { return String(localized: "Not Connected", bundle: .module) }
        if let name = adapter.name { return name }
        return adapter.watts.map { power(Double($0)) } ?? placeholder
    }

    /// "Power Adapter" on external power, "Battery" otherwise.
    static func powerSource(isOnACPower: Bool) -> String {
        isOnACPower
            ? String(localized: "Power Adapter", bundle: .module) : String(localized: "Battery", bundle: .module)
    }

    /// Signed watts with one decimal, for example "−7.5 W", for the history window.
    static func signedPower(_ watts: Double) -> String {
        guard watts.isFinite else { return placeholder }
        return Measurement(value: watts, unit: UnitPower.watts).formatted(
            .measurement(
                width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    /// Watts with at most one decimal, for example "12.3 W".
    private static func power(_ watts: Double) -> String {
        Measurement(value: watts, unit: UnitPower.watts).formatted(
            .measurement(
                width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }
}
