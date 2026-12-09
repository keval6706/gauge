import Foundation
import Testing

@testable import NetworkFeature

extension Tag {
    /// Tests that send real requests over the internet.
    @Tag static var network: Self
}

/// Live requests are opt-in: set `GAUGE_LIVE_NETWORK=1` to run tests tagged `.network`.
/// They never run by default, in CI or with `GAUGE_SKIP_HARDWARE`.
let runLiveNetwork =
    ProcessInfo.processInfo.environment["GAUGE_LIVE_NETWORK"] != nil
    && ProcessInfo.processInfo.environment["GAUGE_SKIP_HARDWARE"] == nil

@Suite struct FreeIPAPIClientLiveTests {
    @Test(.tags(.network), .enabled(if: runLiveNetwork)) func looksUpThePublicIPv4Address() async throws {
        let info = try await FreeIPAPIClient().lookUp(.ipv4)
        #expect(info.family == .ipv4)
        #expect(IPFamily.ipv4.parses(info.address))
    }

    @Test(.tags(.network), .enabled(if: runLiveNetwork)) func looksUpThePublicIPv6Address() async throws {
        let info = try await FallbackPublicAddress.standard.lookUp(.ipv6)
        #expect(info.family == .ipv6)
        #expect(IPFamily.ipv6.parses(info.address))
    }

    @Test(.tags(.network), .enabled(if: runLiveNetwork)) func ipifyAnswersOverIPv6() async throws {
        let info = try await IpifyClient().lookUp(.ipv6)
        #expect(IPFamily.ipv6.parses(info.address))
    }

    @Test(.tags(.network), .enabled(if: runLiveNetwork)) func ipinfoAnswersOverIPv4() async throws {
        let info = try await IPInfoClient().lookUp(.ipv4)
        #expect(IPFamily.ipv4.parses(info.address))
    }

    @Test func requestTargetsTheApprovedEndpoint() {
        #expect(FreeIPAPIClient.host == "free.freeipapi.com")
        #expect(FreeIPAPIClient.path == "/api/v1/json")
        #expect(ForcedFamilyHTTPS.timeout == .seconds(5))
    }
}
