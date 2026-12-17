/// Lets one sample of a model run at a time.
///
/// A sample asked for while another is still reading (the dropdown opening during a tick,
/// say) doesn't run alongside it, where it could finish out of order: it runs once, right
/// after the one in flight. Several asked for meanwhile run as one.
public struct SampleGate: Sendable {
    private var isBusy = false
    private var isAskedAgain = false

    /// Creates an open gate.
    public init() {}

    /// Whether a sample may start now. If not, one more runs when the current one ends.
    public mutating func enter() -> Bool {
        guard !isBusy else {
            isAskedAgain = true
            return false
        }
        isBusy = true
        return true
    }

    /// Ends a sample. True when another was asked for meanwhile: the gate stays closed and
    /// the caller samples again.
    public mutating func leave() -> Bool {
        guard isAskedAgain else {
            isBusy = false
            return false
        }
        isAskedAgain = false
        return true
    }
}
