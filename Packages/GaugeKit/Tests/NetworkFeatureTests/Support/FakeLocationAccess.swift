@testable import NetworkFeature

/// Records Location requests instead of showing the system prompt.
@MainActor final class FakeLocationAccess: LocationAccess {
    var isAuthorized = false
    private(set) var requestCount = 0
    /// How many times ``isDenied`` was read.
    private(set) var deniedReads = 0
    private var denied = false

    var isDenied: Bool {
        get {
            deniedReads += 1
            return denied
        }
        set { denied = newValue }
    }

    func requestAccess() {
        requestCount += 1
    }
}
