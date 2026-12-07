// Apple Silicon temperature sensors through the IOHIDEventSystem, ported from the
// smcdump prototype. Hand-written because no maintained library exposes these sensors.
// Creating the client, matching and reading events use private calls (CPrivateHID);
// service enumeration and properties are public IOKit API. CF objects are ARC-managed.

import CPrivateHID
import CoreFoundation
import IOKit.hidsystem

/// One temperature reading from a HID sensor.
public struct HIDTemperatureSensor: Sendable, Equatable {
    /// The sensor's product name, e.g. `PMU tdie1`.
    public let name: String
    /// The current temperature in degrees Celsius.
    public let celsius: Double
}

/// Reads temperature sensors exposed through the IOHIDEventSystem.
public enum HIDSensors {
    private static let usagePageAppleVendor = 0xff00
    private static let usageTemperatureSensor = 5
    private static let eventTypeTemperature: Int64 = 15
    private static let temperatureField = Int32(eventTypeTemperature << 16)
    private static let unnamed = "(unnamed)"

    /// Current readings of every HID temperature sensor; sensors without a current
    /// event are omitted. Returns an empty array if the event system is unavailable.
    public static func temperatures() -> [HIDTemperatureSensor] {
        guard let client = IOHIDEventSystemClientCreate(kCFAllocatorDefault) else { return [] }
        let matching =
            [
                "PrimaryUsagePage": usagePageAppleVendor,
                "PrimaryUsage": usageTemperatureSensor,
            ] as CFDictionary
        _ = IOHIDEventSystemClientSetMatching(client, matching)
        // Service clients are not documented to retain their parent event-system client,
        // and `client` has no use after CopyServices, so ARC could otherwise release it
        // before the loop reads events. Keep it alive until enumeration finishes.
        return withExtendedLifetime(client) {
            guard let services = IOHIDEventSystemClientCopyServices(client) else { return [] }
            return (0..<CFArrayGetCount(services)).compactMap { index in
                guard let pointer = CFArrayGetValueAtIndex(services, index) else { return nil }
                let service = unsafeBitCast(pointer, to: IOHIDServiceClient.self)
                return reading(from: service)
            }
        }
    }

    private static func reading(from service: IOHIDServiceClient) -> HIDTemperatureSensor? {
        guard let event = IOHIDServiceClientCopyEvent(service, eventTypeTemperature, 0, 0) else {
            return nil
        }
        let name = IOHIDServiceClientCopyProperty(service, "Product" as CFString) as? String
        return HIDTemperatureSensor(
            name: name ?? unnamed, celsius: IOHIDEventGetFloatValue(event, temperatureField))
    }
}
