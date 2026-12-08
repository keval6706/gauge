import Foundation
import IOKit

/// The battery of an Apple Bluetooth accessory (mouse, keyboard, trackpad), as the HID
/// driver reports it.
public struct HIDAccessoryBattery: Sendable, Equatable {
    /// The accessory's Bluetooth address, lowercased with `:` separators.
    public let address: String
    /// The product name; empty when the driver doesn't report one (the Magic Mouse doesn't).
    public let product: String
    /// The charge, 0…100.
    public let percent: Int

    /// Creates a reading.
    public init(address: String, product: String, percent: Int) {
        self.address = address
        self.product = product
        self.percent = percent
    }
}

/// Reads the batteries of connected Apple accessories from the IOKit registry. Public
/// API, no permission needed; an accessory is listed only while it is connected.
public enum AccessoryBatteries {
    static let serviceClass = "AppleDeviceManagementHIDEventService"
    private static let percentKey = "BatteryPercent"
    private static let addressKey = "DeviceAddress"
    private static let productKey = "Product"

    /// Every connected accessory that reports a battery. Empty if none, or if the
    /// registry can't be read.
    public static func read() -> [HIDAccessoryBattery] {
        var iterator: io_iterator_t = IO_OBJECT_NULL
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(serviceClass), &iterator)
        guard result == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var batteries: [HIDAccessoryBattery] = []
        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }
            if let battery = properties(of: service).flatMap(battery(from:)) {
                batteries.append(battery)
            }
        }
        return batteries
    }

    /// The battery described by a service's registry properties, or `nil` without a level
    /// in 0…100 or an address.
    static func battery(from properties: [String: Any]) -> HIDAccessoryBattery? {
        guard let percent = properties[percentKey] as? Int, (0...100).contains(percent),
            let address = properties[addressKey] as? String, !address.isEmpty
        else { return nil }
        let product = properties[productKey] as? String ?? ""
        return HIDAccessoryBattery(address: normalizedAddress(address), product: product, percent: percent)
    }

    /// `address` in the form `system_profiler` uses: lowercased, with `:` separators.
    public static func normalizedAddress(_ address: String) -> String {
        address.lowercased().replacingOccurrences(of: "-", with: ":")
    }

    private static func properties(of service: io_object_t) -> [String: Any]? {
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS
        else { return nil }
        return properties?.takeRetainedValue() as? [String: Any]
    }
}
