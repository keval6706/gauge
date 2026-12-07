import Foundation
import IOKit

/// Battery details from the `AppleSmartBattery` registry entry.
public struct SmartBatteryProperties: Sendable, Equatable {
    /// Charge cycles completed.
    public let cycleCount: Int?
    /// Capacity when new, in mAh.
    public let designCapacity: Int?
    /// Capacity at full charge today, in mAh (what System Settings compares with design capacity).
    public let nominalChargeCapacity: Int?
    /// Battery voltage in millivolts.
    public let voltageMillivolts: Int?
    /// Battery current in milliamps: positive while charging, negative while discharging.
    public let amperageMilliamps: Int?
    /// Battery temperature in degrees Celsius, if the registry reports one.
    public let temperatureCelsius: Double?

    /// Creates a set of properties.
    public init(
        cycleCount: Int?, designCapacity: Int?, nominalChargeCapacity: Int?, voltageMillivolts: Int?,
        amperageMilliamps: Int?, temperatureCelsius: Double?
    ) {
        self.cycleCount = cycleCount
        self.designCapacity = designCapacity
        self.nominalChargeCapacity = nominalChargeCapacity
        self.voltageMillivolts = voltageMillivolts
        self.amperageMilliamps = amperageMilliamps
        self.temperatureCelsius = temperatureCelsius
    }
}

/// Reads the `AppleSmartBattery` IOKit service and the battery's SMC temperature.
public enum SmartBattery {
    static let serviceName = "AppleSmartBattery"
    /// Nested dictionary that holds the capacity figures on Apple Silicon.
    static let batteryDataKey = "BatteryData"
    /// The registry's `Temperature` is in hundredths of a degree Celsius.
    static let temperatureScale = 100.0
    /// The SMC key of the battery temperature sensor.
    static let smcTemperatureKey = "TB0T"
    /// Readings outside this range are treated as a sensor fault.
    static let plausibleCelsius = 0.0...100.0

    /// Reads the battery's registry properties.
    /// - Throws: `SystemKitError.serviceNotFound("AppleSmartBattery")` when the Mac has no
    ///   battery, or `SystemKitError.kernel` if its properties can't be read.
    public static func read() throws -> SmartBatteryProperties {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(serviceName))
        guard service != IO_OBJECT_NULL else { throw SystemKitError.serviceNotFound(serviceName) }
        defer { IOObjectRelease(service) }
        var properties: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0)
        guard result == KERN_SUCCESS, let dictionary = properties?.takeRetainedValue() as? [String: Any] else {
            throw SystemKitError.kernel(operation: "IORegistryEntryCreateCFProperties", code: result)
        }
        return parse(dictionary)
    }

    /// Extracts the properties, looking each capacity key up at the top level first and
    /// then in the nested `BatteryData` dictionary.
    static func parse(_ properties: [String: Any]) -> SmartBatteryProperties {
        let nested = properties[batteryDataKey] as? [String: Any] ?? [:]
        func number(_ key: String) -> NSNumber? {
            (properties[key] as? NSNumber) ?? (nested[key] as? NSNumber)
        }
        return SmartBatteryProperties(
            cycleCount: number("CycleCount")?.intValue,
            designCapacity: number("DesignCapacity")?.intValue,
            nominalChargeCapacity: number("NominalChargeCapacity")?.intValue,
            voltageMillivolts: number("Voltage")?.intValue,
            // Negative currents arrive as UInt64 two's complement; reinterpreting the bits
            // gives the signed value either way.
            amperageMilliamps: number("Amperage").map { Int(Int64(truncatingIfNeeded: $0.uint64Value)) },
            temperatureCelsius: number("Temperature").map { $0.doubleValue / temperatureScale })
    }

    /// The battery temperature from the SMC (key `TB0T`), or `nil` if absent or implausible.
    public static func smcTemperature(_ smc: SMCConnection) -> Double? {
        guard let key = SMCKey(smcTemperatureKey), let celsius = try? smc.read(key).number,
            plausibleCelsius.contains(celsius)
        else { return nil }
        return celsius
    }
}
