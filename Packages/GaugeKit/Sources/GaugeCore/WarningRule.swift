/// Describes when a menu bar item should switch to its warning appearance.
public struct WarningRule: Sendable, Equatable {
    /// Which side of the threshold triggers the warning.
    public enum Comparison: String, Sendable {
        /// Triggers when the value is at or above the threshold.
        case above
        /// Triggers when the value is at or below the threshold.
        case below
    }

    /// Which side of the threshold triggers the warning.
    public let comparison: Comparison
    /// The allowed range for the threshold.
    public let range: ClosedRange<Double>
    /// The increment used when adjusting the threshold.
    public let step: Double
    /// The threshold used until the user changes it.
    public let defaultThreshold: Double
    /// Whether the warning is on until the user changes it.
    public let defaultEnabled: Bool

    /// Creates a rule.
    public init(
        comparison: Comparison,
        range: ClosedRange<Double>,
        step: Double,
        defaultThreshold: Double,
        defaultEnabled: Bool
    ) {
        self.comparison = comparison
        self.range = range
        self.step = step
        self.defaultThreshold = defaultThreshold
        self.defaultEnabled = defaultEnabled
    }

    /// A switch-only rule: the warning is on or off, with no threshold to adjust. It
    /// triggers when the reported warning value is 1 (for example, "pressure is critical").
    public static func onOff(defaultEnabled: Bool) -> WarningRule {
        WarningRule(comparison: .above, range: 1...1, step: 1, defaultThreshold: 1, defaultEnabled: defaultEnabled)
    }

    /// Whether the user can move the threshold, so Settings shows a slider; false for
    /// ``onOff(defaultEnabled:)`` rules, which show only a switch.
    public var hasAdjustableThreshold: Bool { range.lowerBound < range.upperBound }

    /// Whether `value` triggers the warning. Always false when `enabled` is
    /// false or `value` is nil; `threshold` is clamped into ``range``.
    public func isTriggered(value: Double?, threshold: Double, enabled: Bool) -> Bool {
        guard enabled, let value else { return false }
        let limit = min(max(threshold, range.lowerBound), range.upperBound)
        switch comparison {
        case .above: return value >= limit
        case .below: return value <= limit
        }
    }
}
