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
        let en0 = InterfaceRate(
            name: "en0", download: 1_000_000, upload: 250_000, receivedBytes: 2_000_000, sentBytes: 500_000)
        #expect(usage.interfaces == [en0])
    }

    @Test func wrappedCounterCountsAcrossTheWrap() {
        #expect(counterDelta(old: UInt32.max - 99, new: 400, linkChanged: false) == 500)
    }

    @Test func counterResetAfterLinkChangeCountsFromZero() {
        #expect(counterDelta(old: 1_000_000, new: 3_000, linkChanged: true) == 3_000)
        #expect(counterDelta(old: 1_000, new: 3_000, linkChanged: true) == 2_000)
    }

    @Test func restartWithoutALinkChangeCountsNothing() {
        // A drop from 1 MB to 3 kB in 1 s would be a "wrap" of about 4.29 GB, about 34 Gb/s:
        // faster than the 25 Gb/s allowed when the link speed is unknown, so a restart.
        #expect(counterDelta(old: 1_000_000, new: 3_000, linkChanged: false) == 0)
        // A drop near the top of the range is a genuine wrap of about 1.3 GB (10.4 Gb/s).
        #expect(counterDelta(old: 3_000_000_000, new: 1_000, linkChanged: false) == 1_294_968_296)
    }

    @Test func restartBetweenSnapshotsAddsNoPhantomGigabytes() throws {
        // On a 1 Gb/s link the ceiling is 12.5 Gb/s; this "wrap" of 2.29 GB in 1 s implies 18 Gb/s.
        let old = snapshot([record("en0", in: 2_000_000_000, out: 7, baudRate: 1_000_000_000)], at: 0)
        let new = snapshot([record("en0", in: 5_000, out: 9, baudRate: 1_000_000_000)], at: 1)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.receivedBytes == 0)
        #expect(usage.sentBytes == 2)
    }

    @Test func realWrapAtTenGigabitsOverATwoSecondTickIsCounted() throws {
        // 10 Gb/s for 2 s is 2.5 GB, which crosses 2^32 from 3 GB. The driver reports 1 Gb/s
        // (the 32-bit field saturates), so the ceiling is the 10 Gb/s floor plus 25%.
        let bytes: UInt64 = 2_500_000_000
        let start: UInt32 = 3_000_000_000
        let end = UInt32(truncatingIfNeeded: UInt64(start) + bytes)
        let old = snapshot([record("en0", in: start, out: 0, baudRate: 1_000_000_000)], at: 0)
        let new = snapshot([record("en0", in: end, out: 0, baudRate: 1_000_000_000)], at: 2)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.receivedBytes == bytes)
        #expect(usage.download == 1_250_000_000)
    }

    @Test func realWrapOverATwentySecondIntervalIsCounted() throws {
        // About 1.5 Gb/s for 20 s is 3.75 GB: a wrap larger than 2^31 that is still plausible.
        let bytes: UInt64 = 3_750_000_000
        let start: UInt32 = 2_000_000_000
        let end = UInt32(truncatingIfNeeded: UInt64(start) + bytes)
        let old = snapshot([record("en0", in: start, out: 0)], at: 0)
        let new = snapshot([record("en0", in: end, out: 0)], at: 20)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.receivedBytes == bytes)
    }

    @Test func counterRestartOnAShortTickStillCountsNothing() throws {
        let old = snapshot([record("en0", in: 900_000, out: 0, baudRate: 1_000_000_000)], at: 0)
        let new = snapshot([record("en0", in: 4_000, out: 0, baudRate: 1_000_000_000)], at: 1)
        #expect(try #require(networkUsage(from: old, to: new)).receivedBytes == 0)
    }

    @Test func wrapCeilingFollowsTheLinkSpeed() {
        #expect(wrapCeiling(baudRate: nil) == 25_000_000_000)
        #expect(wrapCeiling(baudRate: 1_000_000_000) == 12_500_000_000)
        #expect(wrapCeiling(baudRate: 40_000_000_000) == 50_000_000_000)
    }

    @Test func absurdRateIsTreatedAsAReset() throws {
        // 3.9 GB in 250 ms is about 125 Gb/s: faster than any interface, so a reset.
        let old = snapshot([record("en0", in: 0, out: 0)], at: .zero)
        let new = snapshot([record("en0", in: 3_900_000_000, out: 1_000)], at: .milliseconds(250))
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.receivedBytes == 0)
        #expect(usage.sentBytes == 1_000)
        #expect(plausibleDelta(1_000_000_000, over: 1) == 1_000_000_000)
    }

    @Test func sleepLengthIntervalAveragesLow() throws {
        let old = snapshot([record("en0", in: 0, out: 0)], at: 0)
        let new = snapshot([record("en0", in: 3_600_000, out: 0)], at: 3_600)
        let usage = try #require(networkUsage(from: old, to: new))
        #expect(usage.download == 1_000)
        #expect(usage.receivedBytes == 3_600_000)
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
