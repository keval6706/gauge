// Apple Silicon temperature sensors through the IOHIDEventSystem, ported from the
// smcdump prototype. Hand-written because no maintained library exposes these sensors.
// Creating the client, matching and reading events use private calls, looked up at run
// time (`HIDCalls`) so a macOS without them still launches; service enumeration and
// properties are public IOKit API. CF objects are ARC-managed.

import CPrivateHID
import CoreFoundation
import Darwin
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

    /// Whether this macOS still has the private calls the sensors need.
    public static var isAvailable: Bool { HIDCalls.shared != nil }

    /// Current readings of every HID temperature sensor; sensors without a current
    /// event are omitted. Returns an empty array if the event system or its private calls
    /// are unavailable.
    public static func temperatures() -> [HIDTemperatureSensor] {
        guard let calls = HIDCalls.shared,
            let client = calls.create(kCFAllocatorDefault)?.takeRetainedValue()
        else { return [] }
        let matching =
            [
                "PrimaryUsagePage": usagePageAppleVendor,
                "PrimaryUsage": usageTemperatureSensor,
            ] as CFDictionary
        calls.setMatching(client, matching)
        // Service clients are not documented to retain their parent event-system client,
        // and `client` has no use after CopyServices, so ARC could otherwise release it
        // before the loop reads events. Keep it alive until enumeration finishes.
        return withExtendedLifetime(client) {
            guard let services = IOHIDEventSystemClientCopyServices(client) else { return [] }
            return (0..<CFArrayGetCount(services)).compactMap { index in
                guard let pointer = CFArrayGetValueAtIndex(services, index) else { return nil }
                let service = unsafeBitCast(pointer, to: IOHIDServiceClient.self)
                return reading(from: service, calls: calls)
            }
        }
    }

    private static func reading(from service: IOHIDServiceClient, calls: HIDCalls) -> HIDTemperatureSensor? {
        guard let event = calls.copyEvent(service, eventTypeTemperature, 0, 0)?.takeRetainedValue() else {
            return nil
        }
        let name = IOHIDServiceClientCopyProperty(service, "Product" as CFString) as? String
        return HIDTemperatureSensor(name: name ?? unnamed, celsius: calls.floatValue(event, temperatureField))
    }
}

/// IOKit's private IOHIDEventSystem calls, looked up at run time; nil when any is missing.
private struct HIDCalls: @unchecked Sendable {
    typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<IOHIDEventSystemClient>?
    typealias SetMatching = @convention(c) (IOHIDEventSystemClient, CFDictionary) -> Void
    typealias CopyEvent = @convention(c) (IOHIDServiceClient, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    typealias FloatValue = @convention(c) (CFTypeRef, Int32) -> Double

    /// A full event system client, whose services deliver events.
    let create: Create
    /// Limits the client's services to those matching a dictionary. It reports no result;
    /// services that aren't sensors have no temperature event and are skipped anyway.
    let setMatching: SetMatching
    /// A service's current event of a type (15 = temperature), or nil.
    let copyEvent: CopyEvent
    /// A floating-point field of an event (temperature field = 15 << 16).
    let floatValue: FloatValue

    static let shared: HIDCalls? = {
        let handle = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
        guard let create = dlsym(handle, "IOHIDEventSystemClientCreate"),
            let setMatching = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
            let copyEvent = dlsym(handle, "IOHIDServiceClientCopyEvent"),
            let floatValue = dlsym(handle, "IOHIDEventGetFloatValue")
        else { return nil }
        return HIDCalls(
            create: unsafeBitCast(create, to: Create.self),
            setMatching: unsafeBitCast(setMatching, to: SetMatching.self),
            copyEvent: unsafeBitCast(copyEvent, to: CopyEvent.self),
            floatValue: unsafeBitCast(floatValue, to: FloatValue.self))
    }()
}
