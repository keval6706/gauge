import SystemKit
import Testing

@testable import NetworkFeature

@Suite struct NetworkRateCalculatorTests {
    private let s0 = snapshot([record("en0", in: 0, out: 0)], at: 0)
    private let s2 = snapshot([record("en0", in: 2_000_000, out: 500_000)], at: 2)

    @Test func ratesAreBytesPerSecondOverTheInterval() throws {
        let usage = try #require(networkUsage(from: s0, to: s2))
        #expect(usage.download == 1_000_000)
        #expect(usage.upload == 250_000)
        #expect(usage.receivedBytes == 2_000_000)
        #expect(usage.sentBytes == 500_000)
        #expect(usage.interfaces == [InterfaceRate(name: "en0", download: 1_000_000, upload: 250_000)])
    }

    @Test func wrappedCounterCountsAcrossTheWrap() {
        #expect(counterDelta(old: UInt32.max - 99, new: 400, linkChanged: false) == 500)
    }

    @Test func counterResetAfterLinkChangeCountsFromZero() {
        #expect(counterDelta(old: 1_000_000, new: 3_000, linkChanged: true) == 3_000)
        #expect(counterDelta(old: 1_000, new: 3_000, linkChanged: true) == 2_000)
    }

    @Test func linkChangeIsReadFromLastChange() throws {
        let old = snapshot([record("en0", in: 1_000_000, out: 0, lastChange: 1)], at: 0)
        let new = snapshot([record("en0", in: 3_000, out: 0, lastChange: 2)], at: 1)
        #expect(try #require(networkUsage(from: old, to: new)).receivedBytes == 3_000)
    }

    @Test func interfaceThatAppearedIsSkippedUntilItHasABaseline() throws {
        let ports: [HardwarePort] = [.en0Wifi, .en7Ethernet]
        let old = snapshot([record("en0", in: 0, out: 0)], ports: ports, at: 0)
        let new = snapshot(
            [record("en0", in: 2_000_000, out: 500_000), record("en7", in: 9_000_000, out: 9_000_000)], ports: ports,
            at: 2)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.interfaces.map(\.name) == ["en0"])
        #expect(usage.receivedBytes == 2_000_000)
        #expect(usage.download == 1_000_000)
    }

    @Test func interfaceThatDisappearedIsDropped() throws {
        let ports: [HardwarePort] = [.en0Wifi, .en7Ethernet]
        let old = snapshot([record("en0", in: 0, out: 0), record("en7", in: 5, out: 5)], ports: ports, at: 0)
        let new = snapshot([record("en0", in: 2_000_000, out: 500_000)], ports: ports, at: 2)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.interfaces.map(\.name) == ["en0"])
        #expect(usage.sentBytes == 500_000)
    }

    @Test func vpnLoopbackAndBridgeAreNotCounted() throws {
        let ports: [HardwarePort] = [.en0Wifi, .bridge0]
        let names = ["en0", "utun3", "lo0", "bridge0", "awdl0"]
        let old = snapshot(names.map { record($0, in: 0, out: 0) }, ports: ports, at: 0)
        let new = snapshot(names.map { record($0, in: 2_000_000, out: 500_000) }, ports: ports, at: 2)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.interfaces.map(\.name) == ["en0"])
        #expect(usage.download == 1_000_000)
        #expect(usage.upload == 250_000)
        #expect(usage.receivedBytes == 2_000_000)
        #expect(usage.sentBytes == 500_000)
    }

    @Test func zeroOrNegativeIntervalYieldsNil() {
        let same = snapshot([record("en0", in: 10, out: 10)], at: 0)
        #expect(networkUsage(from: s0, to: same) == nil)
        #expect(networkUsage(from: s2, to: s0) == nil)
    }

    @Test func onlyWiFiAndEthernetPortsAreCounted() {
        #expect(isCounted("en0", ports: [.en0Wifi]))
        #expect(isCounted("en7", ports: [.en7Ethernet]))
        #expect(!isCounted("bridge0", ports: [.bridge0]))
        #expect(!isCounted("utun3", ports: [.en0Wifi]))
    }
}
