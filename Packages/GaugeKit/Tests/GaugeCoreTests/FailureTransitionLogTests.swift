import Testing

@testable import GaugeCore

@Suite struct FailureTransitionLogTests {
    private struct Failure: Error {}

    @Test func logsOnlyWhenFailingStartsAndStops() {
        let log = FailureTransitionLog(category: "test", subject: "Swap usage")
        #expect(!log.recordSuccess())
        #expect(log.recordFailure(Failure()))
        #expect(!log.recordFailure(Failure()))
        #expect(!log.recordFailure(Failure()))
        #expect(log.recordSuccess())
        #expect(!log.recordSuccess())
        #expect(log.recordFailure(Failure()))
    }

    @Test func recordReturnsTheValueAndLogsAFailedResult() {
        let log = FailureTransitionLog(category: "test", subject: "Pressure")
        #expect(log.value { 3 } == 3)
        #expect(log.value { () throws -> Int in throw Failure() } == nil)
        #expect(!log.recordFailure(Failure()))
        #expect(log.value { 4 } == 4)
        #expect(!log.recordSuccess())
    }
}
