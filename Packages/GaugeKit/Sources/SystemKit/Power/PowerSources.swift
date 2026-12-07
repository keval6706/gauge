import Foundation
import IOKit.ps

/// The internal battery as the power-source API reports it.
public struct PowerSourceStatus: Sendable, Equatable {
    /// Current charge in IOPS units (a percentage on Apple Silicon).
    public let currentCapacity: Int
    /// Full charge in the same units as `currentCapacity`.
    public let maxCapacity: Int
    /// Whether the Mac draws from an external power source.
    public let isOnACPower: Bool
    /// Whether the battery is charging right now.
    public let isCharging: Bool
    /// Whether the battery reports itself fully charged.
    public let isCharged: Bool
    /// Estimated minutes until empty; `nil` while the system is still calculating, or absent.
    public let minutesToEmpty: Int?
    /// Estimated minutes until full; `nil` while the system is still calculating, or absent.
    public let minutesToFull: Int?
    /// The battery health condition, such as "Check Battery"; `nil` when healthy.
    public let healthCondition: String?

    /// Creates a status.
    public init(
        currentCapacity: Int, maxCapacity: Int, isOnACPower: Bool, isCharging: Bool, isCharged: Bool,
        minutesToEmpty: Int?, minutesToFull: Int?, healthCondition: String?
    ) {
        self.currentCapacity = currentCapacity
        self.maxCapacity = maxCapacity
        self.isOnACPower = isOnACPower
        self.isCharging = isCharging
        self.isCharged = isCharged
        self.minutesToEmpty = minutesToEmpty
        self.minutesToFull = minutesToFull
        self.healthCondition = healthCondition
    }
}

/// The connected power adapter.
public struct PowerAdapterDetails: Sendable, Equatable {
    /// The adapter's rated power in watts, if reported.
    public let watts: Int?
    /// The adapter's name, such as "140W USB-C Power Adapter", if reported.
    public let name: String?

    /// Creates adapter details.
    public init(watts: Int?, name: String?) {
        self.watts = watts
        self.name = name
    }
}

/// Reads the public IOKit power-source API (`IOKit.ps`).
public enum PowerSources {
    /// The internal battery's status, or `nil` when the Mac has none (desktops, most VMs).
    public static func internalBattery() -> PowerSourceStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard
                let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
                    as? [String: Any]
            else { continue }
            if let status = parseBattery(description) { return status }
        }
        return nil
    }

    /// The connected power adapter, or `nil` when none is attached.
    public static func adapter() -> PowerAdapterDetails? {
        guard let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any]
        else { return nil }
        return parseAdapter(details)
    }

    /// Parses one power-source description; `nil` unless it is a present internal battery.
    static func parseBattery(_ description: [String: Any]) -> PowerSourceStatus? {
        guard description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
            description[kIOPSIsPresentKey] as? Bool == true
        else { return nil }
        return PowerSourceStatus(
            currentCapacity: integer(description[kIOPSCurrentCapacityKey]) ?? 0,
            maxCapacity: integer(description[kIOPSMaxCapacityKey]) ?? 0,
            isOnACPower: description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
            isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
            isCharged: description[kIOPSIsChargedKey] as? Bool ?? false,
            minutesToEmpty: minutes(description[kIOPSTimeToEmptyKey]),
            minutesToFull: minutes(description[kIOPSTimeToFullChargeKey]),
            healthCondition: description[kIOPSBatteryHealthConditionKey] as? String)
    }

    /// Parses the dictionary from `IOPSCopyExternalPowerAdapterDetails`.
    static func parseAdapter(_ details: [String: Any]) -> PowerAdapterDetails {
        PowerAdapterDetails(
            watts: integer(details[kIOPSPowerAdapterWattsKey]), name: details[kIOPSNameKey] as? String)
    }

    /// A time estimate in minutes; negative values mean "still calculating".
    private static func minutes(_ value: Any?) -> Int? {
        guard let minutes = integer(value), minutes >= 0 else { return nil }
        return minutes
    }

    private static func integer(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue
    }
}
