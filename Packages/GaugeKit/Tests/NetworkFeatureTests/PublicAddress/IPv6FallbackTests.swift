import Foundation
import Testing

@testable import NetworkFeature

@Suite struct IpifyResponseTests {
    @Test func decodesAnIPv6Address() throws {
        let info = try IpifyResponse.decode(Data(#"{"ip":"2001:db8::1"}"#.utf8), family: .ipv6)
        #expect(info.family == .ipv6)
        #expect(info.address == "2001:db8::1")
        #expect(info.countryCode == nil)
        #expect(info.organization == nil)
    }

    @Test func rejectsABadBody() {
        #expect(throws: PublicAddressError.malformedResponse) {
            try IpifyResponse.decode(Data("not json".utf8), family: .ipv6)
        }
        #expect(throws: PublicAddressError.malformedResponse) {
            try IpifyResponse.decode(Data(#"{"address":"2001:db8::1"}"#.utf8), family: .ipv6)
        }
        #expect(throws: PublicAddressError.invalidAddress) {
            try IpifyResponse.decode(Data(#"{"ip":"203.0.113.7"}"#.utf8), family: .ipv6)
        }
        #expect(throws: PublicAddressError.invalidAddress) {
            try IpifyResponse.decode(Data(#"{"ip":"fe80::1%en0"}"#.utf8), family: .ipv6)
        }
    }

    @Test func requestTargetsTheApprovedEndpoint() {
        #expect(IpifyClient.host == "api64.ipify.org")
        #expect(IpifyClient.path == "/?format=json")
    }
}

@Suite struct FallbackPublicAddressTests {
    private let ipifyAnswer = PublicAddressInfo(
        family: .ipv6, address: "2001:db8::99", countryCode: nil, countryName: nil, regionName: nil, asn: nil,
        organization: nil)

    @Test func noFallbackWhenTheIPv6LookupSucceeds() async throws {
        let primary = FakePublicAddress.both()
        let fallback = FakePublicAddress([.ipv6: .success(ipifyAnswer)])
        let client = FallbackPublicAddress(primary: primary, ipv6Fallback: fallback)
        #expect(try await client.lookUp(.ipv6) == .fixtureV6)
        #expect(fallback.requests.isEmpty)
    }

    @Test func fallsBackWhenTheIPv6LookupFails() async throws {
        let primary = FakePublicAddress([.ipv4: .success(.fixtureV4), .ipv6: .failure(.httpStatus(520))])
        let fallback = FakePublicAddress([.ipv6: .success(ipifyAnswer)])
        let client = FallbackPublicAddress(primary: primary, ipv6Fallback: fallback)
        #expect(try await client.lookUp(.ipv6) == ipifyAnswer)
        #expect(fallback.requests == [.ipv6])
    }

    @Test func aBadFallbackAnswerIsAFailure() async {
        let primary = FakePublicAddress([.ipv6: .failure(.timedOut)])
        let fallback = FakePublicAddress([.ipv6: .failure(.malformedResponse)])
        let client = FallbackPublicAddress(primary: primary, ipv6Fallback: fallback)
        await #expect(throws: PublicAddressError.timedOut) { try await client.lookUp(.ipv6) }
        #expect(fallback.requests == [.ipv6])
    }

    @Test func ipv4NeverFallsBack() async {
        let primary = FakePublicAddress([.ipv4: .failure(.timedOut)])
        let fallback = FakePublicAddress([.ipv4: .success(.fixtureV4)])
        let client = FallbackPublicAddress(primary: primary, ipv6Fallback: fallback)
        await #expect(throws: PublicAddressError.timedOut) { try await client.lookUp(.ipv4) }
        #expect(fallback.requests.isEmpty)
    }
}
