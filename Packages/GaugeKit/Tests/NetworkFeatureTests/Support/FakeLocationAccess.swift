@testable import NetworkFeature

/// Records Location requests instead of showing the system prompt.
@MainActor final class FakeLocationAccess: LocationAccess {
    var isAuthorized = false
    private(set) var requestCount = 0

    func requestAccess() {
        requestCount += 1
    }
}
