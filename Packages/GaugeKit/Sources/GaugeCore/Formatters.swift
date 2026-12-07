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
        guard let whole = Int(exactly: value.rounded(.toNearestOrAwayFromZero)) else {
            return "—"
        }
        return "\(whole)°"
    }

    private static let rateUnits: [(scale: Double, name: String)] = [
        (1, "B/s"), (1_000, "KB/s"), (1_000_000, "MB/s"), (1_000_000_000, "GB/s"),
    ]

    /// Formats a byte rate using base-1000 units (B, KB, MB, GB).
    ///
    /// The unit is chosen from the number that will actually be printed, so values
    /// never display as "1000 KB/s".
    public static func bytesPerSecond(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let v = max(value, 0)
        let start = rateUnits.lastIndex(where: { v >= $0.scale }) ?? 0
        return formatRate(v, unitIndex: start)
    }

    private static func formatRate(_ v: Double, unitIndex: Int) -> String {
        let unit = rateUnits[unitIndex]
        let scaled = v / unit.scale
        let whole = scaled.rounded(.toNearestOrAwayFromZero)
        let tenths = (scaled * 10).rounded(.toNearestOrAwayFromZero) / 10
        let usesDecimal = unitIndex > 0 && tenths < 10
        let printed = usesDecimal ? tenths : whole
        if printed >= 1000, unitIndex < rateUnits.count - 1 {
            return formatRate(v, unitIndex: unitIndex + 1)
        }
        if usesDecimal {
            let text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), tenths)
            return "\(text) \(unit.name)"
        }
        guard let integer = Int(exactly: whole) else { return "—" }
        return "\(integer) \(unit.name)"
    }
}
