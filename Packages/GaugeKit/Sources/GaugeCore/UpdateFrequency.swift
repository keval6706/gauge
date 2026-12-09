/// How often Gauge samples, as offered in Settings → General.
///
/// Stored as its interval in whole seconds under `sampling.intervalSeconds`, the key the
/// older 1, 2 and 5 second choices used, so those keep their meaning.
public enum UpdateFrequency: Int, Sendable, CaseIterable, Identifiable {
    /// Every 5 seconds.
    case verySlow = 5
    /// Every 3 seconds.
    case slow = 3
    /// Every 2 seconds, the default.
    case medium = 2
    /// Every second.
    case fast = 1

    /// The frequency used until the user picks one.
    public static let defaultValue = UpdateFrequency.medium

    /// Stable identifier, equal to the raw value.
    public var id: Int { rawValue }

    /// Seconds between samples.
    public var seconds: Int { rawValue }

    /// Time between samples.
    public var interval: Duration { .seconds(seconds) }

    /// The frequency whose interval is nearest `seconds`; a tie goes to the slower one, and
    /// zero or less, which no choice ever stored, reads as ``defaultValue``.
    public init(nearestSeconds seconds: Int) {
        guard seconds >= 1 else {
            self = Self.defaultValue
            return
        }
        let slowestFirst = Self.allCases
        self =
            slowestFirst.min { first, second in
                abs(first.seconds - seconds) < abs(second.seconds - seconds)
            } ?? Self.defaultValue
    }
}
