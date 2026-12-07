/// Whether a dropdown section should show data, a spinner or "no data".
///
/// A missing value means two different things: nothing has arrived yet (``loading``) or a read
/// failed (``unavailable``). Views show a spinner for the first and "No data" for the second.
public enum LoadState: Sendable, Equatable {
    /// No data has arrived yet, but nothing has failed.
    case loading
    /// A read failed; the value can't be shown.
    case unavailable
    /// There is data to show.
    case ready

    /// Decides the state from a model's status and whether it holds data to show.
    ///
    /// - Parameters:
    ///   - status: The model's ``SampleStatus``.
    ///   - hasData: `true` when the value or list the view would show is present and non-empty.
    public init(status: SampleStatus, hasData: Bool) {
        if status == .unavailable {
            self = .unavailable
        } else {
            self = hasData ? .ready : .loading
        }
    }
}
