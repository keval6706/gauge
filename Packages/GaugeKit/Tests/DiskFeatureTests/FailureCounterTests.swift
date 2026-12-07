import GaugeCore
import Testing

@testable import DiskFeature

@Suite struct FailureCounterTests {
    @Test func failureCounterFollowsTheModelRule() {
        var counter = FailureCounter()
        #expect(counter.failure(hasValue: false) == .unavailable)
        #expect(counter.success() == .ok)
        #expect(counter.failure(hasValue: true) == .stale)
        #expect(counter.failure(hasValue: true) == .stale)
        #expect(counter.failure(hasValue: true) == .unavailable)
        #expect(counter.success() == .ok)
        #expect(counter.failure(hasValue: true) == .stale)
    }
}
