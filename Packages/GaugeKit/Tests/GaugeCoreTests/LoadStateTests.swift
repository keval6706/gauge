import Testing

@testable import GaugeCore

@Suite struct LoadStateTests {
    @Test func unavailableStatusWinsOverData() {
        #expect(LoadState(status: .unavailable, hasData: false) == .unavailable)
        #expect(LoadState(status: .unavailable, hasData: true) == .unavailable)
    }

    @Test func noDataYetWithoutFailureIsLoading() {
        #expect(LoadState(status: .stale, hasData: false) == .loading)
        #expect(LoadState(status: .ok, hasData: false) == .loading)
    }

    @Test func dataMakesItReadyEvenWhenStale() {
        #expect(LoadState(status: .ok, hasData: true) == .ready)
        #expect(LoadState(status: .stale, hasData: true) == .ready)
    }
}
