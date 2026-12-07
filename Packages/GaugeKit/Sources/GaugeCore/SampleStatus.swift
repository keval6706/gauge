/// Health of the most recent sample from a data source.
public enum SampleStatus: Sendable, Equatable {
    /// The sample is fresh and valid.
    case ok
    /// The sample is older than expected.
    case stale
    /// The source cannot provide data.
    case unavailable
}
