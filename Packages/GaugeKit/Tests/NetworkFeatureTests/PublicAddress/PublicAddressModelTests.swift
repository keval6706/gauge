import Foundation
import SystemKit
import Testing
import os

@testable import NetworkFeature

/// Polls `condition` on the main actor until it holds or `timeout` passes.
@MainActor private func waitUntil(
    timeout: Duration = .seconds(2), _ condition: @MainActor () -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// A network with en0 as the primary interface at `address`.
private func network(_ address: String, primary: String? = "en0") -> NetworkIdentity {
    NetworkIdentity(snapshot([record("en0", in: 0, out: 0, ipv4: [address])], primary: primary, at: 0))
}

@Suite @MainActor struct PublicAddressModelTests {
    @Test func openingAsksOncePerFamily() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { !model.section.isLoading })
        #expect(client.requestCount(.ipv4) == 1)
        #expect(client.requestCount(.ipv6) == 1)
        #expect(model.section.ipv4 == "203.0.113.7")
        #expect(model.section.ipv6 == "2001:db8::1")
    }

    @Test func reopeningUsesTheCache() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { !model.section.isLoading })
        model.close()
        model.open(network: network("192.168.1.20"))
        model.observe(network: network("192.168.1.20"), isOpen: true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(client.requests.count == 2)
        #expect(model.section.ipv4 == "203.0.113.7")
    }

    @Test func aNetworkChangeWhileOpenRefetches() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { client.requests.count == 2 && !model.section.isLoading })
        client.answer(.ipv4, with: .success(PublicAddressInfo.fixtureV4.with(address: "198.51.100.4")))
        model.observe(network: network("10.0.0.4"), isOpen: true)
        #expect(await waitUntil { model.section.ipv4 == "198.51.100.4" })
        #expect(client.requestCount(.ipv4) == 2)
        #expect(client.requestCount(.ipv6) == 2)
    }

    @Test func aPrimaryInterfaceChangeRefetches() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20", primary: "en0"))
        #expect(await waitUntil { client.requests.count == 2 && !model.section.isLoading })
        model.observe(network: network("192.168.1.20", primary: "utun4"), isOpen: true)
        #expect(await waitUntil { client.requests.count == 4 })
    }

    @Test func anUnknownPrimaryIsNotAChange() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20", primary: nil))
        #expect(await waitUntil { client.requests.count == 2 && !model.section.isLoading })
        model.observe(network: network("192.168.1.20", primary: "en0"), isOpen: true)
        model.observe(network: network("192.168.1.20", primary: nil), isOpen: true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(client.requests.count == 2)
    }

    @Test func aNetworkChangeWhileClosedClearsTheCacheWithoutARequest() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { !model.section.isLoading })
        model.close()
        model.observe(network: network("10.0.0.4"), isOpen: false)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(client.requests.count == 2)
        #expect(model.ipv4 == .idle)
        model.open(network: network("10.0.0.4"))
        #expect(await waitUntil { client.requests.count == 4 })
    }

    @Test func aFailureShowsADashForThatFamilyAndIsRetriedOnTheNextOpen() async {
        let client = FakePublicAddress([.ipv4: .success(.fixtureV4)])
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { !model.section.isLoading })
        #expect(model.ipv6 == .failed)
        #expect(model.section.ipv6 == nil)
        #expect(model.section.ipv4 == "203.0.113.7")
        // Samples while open don't retry it.
        model.observe(network: network("192.168.1.20"), isOpen: true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(client.requestCount(.ipv6) == 1)
        model.close()
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { client.requestCount(.ipv6) == 2 })
        #expect(client.requestCount(.ipv4) == 1)
    }

    @Test func closingCancelsLookupsInFlight() async {
        let client = SlowPublicAddress()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { client.started == 2 })
        model.close()
        #expect(model.ipv4 == .idle)
        #expect(model.ipv6 == .idle)
        #expect(await waitUntil { client.cancelled == 2 })
    }

    @Test func resetForgetsEverything() async {
        let client = FakePublicAddress.both()
        let model = PublicAddressModel(provider: client)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { !model.section.isLoading })
        model.reset()
        #expect(model.ipv4 == .idle)
        #expect(model.ipv6 == .idle)
        model.open(network: network("192.168.1.20"))
        #expect(await waitUntil { client.requests.count == 4 })
    }
}

/// A client whose lookups never finish until cancelled.
private final class SlowPublicAddress: PublicAddressProviding {
    private let counts = OSAllocatedUnfairLockCounter()

    var started: Int { counts.started }
    var cancelled: Int { counts.cancelled }

    func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        counts.start()
        do {
            try await Task.sleep(for: .seconds(30))
        } catch {
            counts.cancel()
            throw PublicAddressError.cancelled
        }
        return .fixtureV4
    }
}

/// Started and cancelled lookups, behind a lock.
private final class OSAllocatedUnfairLockCounter: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (started: 0, cancelled: 0))
    var started: Int { state.withLock { $0.started } }
    var cancelled: Int { state.withLock { $0.cancelled } }
    func start() { state.withLock { $0.started += 1 } }
    func cancel() { state.withLock { $0.cancelled += 1 } }
}

extension PublicAddressInfo {
    /// A copy with a different address.
    func with(address: String) -> PublicAddressInfo {
        PublicAddressInfo(
            family: family, address: address, countryCode: countryCode, countryName: countryName,
            regionName: regionName, asn: asn, organization: organization)
    }
}
