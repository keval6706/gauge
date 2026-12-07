/// Errors raised by SystemKit when talking to low-level system services.
public enum SystemKitError: Error, Equatable, Sendable {
    /// An IOKit service with the given name could not be found.
    case serviceNotFound(String)
    /// A kernel call failed; `code` is the returned `kern_return_t`.
    case kernel(operation: String, code: Int32)
    /// The SMC does not expose the requested key.
    case keyNotFound(String)
}
