/// Stable identifier for a monitoring feature (for example "cpu" or "memory").
public struct FeatureID: Hashable, Sendable, RawRepresentable, ExpressibleByStringLiteral {
    /// The underlying string identifier.
    public let rawValue: String

    /// Creates an identifier from its raw string.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Creates an identifier from a string literal.
    public init(stringLiteral value: String) {
        self.rawValue = value
    }
}
