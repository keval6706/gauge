/// How a menu bar item renders its value.
public enum MenuBarStyle: String, Sendable, CaseIterable, Identifiable {
    /// A symbol followed by the value, for example "42%".
    case value
    /// A text label followed by the value.
    case labelValue
    /// A sparkline of recent history.
    case graph
    /// A circular gauge.
    case ring
    /// A linear gauge.
    case bar
    /// The item's symbol, then recent history as a row of bars in a frame.
    case histogram

    /// Stable identifier, equal to the raw value.
    public var id: String { rawValue }

    /// Whether the style can optionally show the value next to the graphic.
    public var showsOptionalValue: Bool {
        switch self {
        case .graph, .ring, .bar, .histogram: true
        case .value, .labelValue: false
        }
    }
}
