/// What a menu bar item shows right now, independent of the chosen style.
public struct MenuBarReading: Sendable, Equatable {
    /// The formatted value, for example "38%"; `nil` means no live value (renders "—").
    public var valueText: String?
    /// The value as a 0...1 fraction for rings and bars; `nil` draws an empty meter.
    public var fraction: Double?
    /// Recent values, oldest first, for the graph style.
    public var history: [Double]
    /// The range the graph plots `history` in.
    public var historyRange: ClosedRange<Double>
    /// The number compared with the item's `WarningRule` (CPU: the load fraction).
    public var warningValue: Double?

    /// Creates a reading.
    public init(
        valueText: String?,
        fraction: Double?,
        history: [Double] = [],
        historyRange: ClosedRange<Double> = 0...1,
        warningValue: Double?
    ) {
        self.valueText = valueText
        self.fraction = fraction
        self.history = history
        self.historyRange = historyRange
        self.warningValue = warningValue
    }

    /// Whether there is a live value.
    public var isAvailable: Bool { valueText != nil }
}
