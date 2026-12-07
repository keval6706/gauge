import Foundation

/// Unit used when displaying temperatures.
public enum TemperatureUnit: String, Sendable, CaseIterable {
    case celsius
    case fahrenheit
}

/// Locale-independent display formatting for metric values.
public enum Formatters {
    /// Formats a 0...1 fraction as a whole percent; non-finite input yields "—".
    public static func percent(_ fraction: Double) -> String {
        guard fraction.isFinite else { return "—" }
        let clamped = min(max(fraction, 0), 1)
        return "\(Int((clamped * 100).rounded(.toNearestOrAwayFromZero)))%"
    }

    /// Formats a Celsius reading in the requested unit, rounded to whole degrees.
    public static func temperature(celsius: Double, unit: TemperatureUnit) -> String {
        guard celsius.isFinite else { return "—" }
        let value = unit == .celsius ? celsius : celsius * 9 / 5 + 32
        return "\(Int(value.rounded(.toNearestOrAwayFromZero)))°"
    }

    /// Formats a byte rate using base-1000 units (B, KB, MB, GB).
    public static func bytesPerSecond(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let v = max(value, 0)
        let units: [(threshold: Double, name: String)] = [
            (1_000_000_000, "GB/s"), (1_000_000, "MB/s"), (1_000, "KB/s"),
        ]
        guard let unit = units.first(where: { v >= $0.threshold }) else {
            return "\(Int(v.rounded(.toNearestOrAwayFromZero))) B/s"
        }
        let scaled = v / unit.threshold
        if scaled < 10 {
            return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), scaled) + " " + unit.name
        }
        return "\(Int(scaled.rounded(.toNearestOrAwayFromZero))) \(unit.name)"
    }
}
