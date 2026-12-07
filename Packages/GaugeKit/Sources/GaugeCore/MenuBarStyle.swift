/// How a menu bar item renders its value.
public enum MenuBarStyle: String, Sendable, CaseIterable, Identifiable {
    /// Plain text, for example "42%".
    case value
    /// A sparkline of recent history.
    case graph
    /// A circular gauge.
    case ring
    /// A linear gauge.
    case bar

    /// Stable identifier, equal to the raw value.
    public var id: String { rawValue }
}
