/// Errors raised by SystemKit when talking to low-level system services.
public enum SystemKitError: Error, Equatable, Sendable {
    /// An IOKit service with the given name could not be found.
    case serviceNotFound(String)
    /// A kernel call failed; `code` is the returned `kern_return_t`.
    case kernel(operation: String, code: Int32)
    /// The SMC does not expose the requested key.
    case keyNotFound(String)
    /// A command-line tool failed, exited with an error or ran past its time limit.
    case commandFailed(String)
    /// A service answered without a value the reading can't do without, such as a battery's
    /// maximum capacity; showing a made-up value instead would mislead.
    case valueMissing(String)
}
