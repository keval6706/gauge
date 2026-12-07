/// Abstraction over operations that require elevated privileges.
public protocol PrivilegedOperations: Sendable {
    /// Whether privileged operations can currently be performed.
    var isAvailable: Bool { get }
}

/// A `PrivilegedOperations` implementation that never offers any capability.
public struct NoPrivilegedOperations: PrivilegedOperations {
    /// Creates the no-op implementation.
    public init() {}

    /// Always `false`.
    public var isAvailable: Bool { false }
}
