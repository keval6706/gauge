import Foundation
import NetworkFeature
import SystemKit

extension HardwarePort {
    /// The built-in Wi-Fi port on en0.
    static let en0Wifi = HardwarePort(bsdName: "en0", displayName: "Wi-Fi", kind: .wifi)
    /// A wired adapter on en5.
    static let en5Ethernet = HardwarePort(bsdName: "en5", displayName: "Ethernet", kind: .ethernet)
    /// A USB Ethernet adapter on en7.
    static let en7Ethernet = HardwarePort(bsdName: "en7", displayName: "USB 10/100/1000 LAN", kind: .ethernet)
    /// A Thunderbolt bridge, which is not counted.
    static let bridge0 = HardwarePort(bsdName: "bridge0", displayName: "Thunderbolt Bridge", kind: .other)
}

/// A fixed reference time, so snapshot timestamps differ by exactly `at` seconds.
private let origin = ContinuousClock.Instant.now

/// A snapshot of `records` taken `seconds` after a fixed origin.
func snapshot(
    _ records: [InterfaceRecord], ports: [HardwarePort] = [.en0Wifi], primary: String? = nil, wifi: WiFiState? = nil,
    at seconds: Int
) -> NetworkSnapshot {
    snapshot(records, ports: ports, primary: primary, wifi: wifi, at: .seconds(seconds))
}

/// A snapshot of `records` taken `offset` after a fixed origin.
func snapshot(
    _ records: [InterfaceRecord], ports: [HardwarePort] = [.en0Wifi], primary: String? = nil, wifi: WiFiState? = nil,
    at offset: Duration
) -> NetworkSnapshot {
    NetworkSnapshot(
        interfaces: records, ports: ports, primaryInterface: primary, wifi: wifi, timestamp: origin + offset)
}

/// An up, running interface named `name` with the given counters and addresses.
func record(
    _ name: String, in bytesIn: UInt32, out bytesOut: UInt32, lastChange: Int64 = 0, isRunning: Bool = true,
    baudRate: UInt64? = nil, ipv4: [String] = [], ipv6: [String] = []
) -> InterfaceRecord {
    InterfaceRecord(
        name: name, isUp: true, isRunning: isRunning, isLoopback: name.hasPrefix("lo"), bytesIn: bytesIn,
        bytesOut: bytesOut, lastChange: lastChange, baudRate: baudRate, ipv4: ipv4, ipv6: ipv6)
}
