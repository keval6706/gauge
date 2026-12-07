/// Abstraction over operations that require elevated privileges.
///
/// No helper ships yet. Planned uses include fan control and a full process list:
/// unprivileged `proc_pid_rusage` cannot read other users' or system processes.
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
