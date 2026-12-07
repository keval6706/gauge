import Foundation
import Testing

@testable import NetworkFeature

@Suite struct PublicAddressResponseTests {
    @Test func decodesTheIPv4Fixture() throws {
        let info = try PublicAddressResponse.decode(PublicAddressFixtures.ipv4, family: .ipv4)
        #expect(info == .fixtureV4)
    }

    @Test func decodesTheIPv6Fixture() throws {
        let info = try PublicAddressResponse.decode(PublicAddressFixtures.ipv6, family: .ipv6)
        #expect(info == .fixtureV6)
    }

    @Test func rejectsMalformedJSON() {
        #expect(throws: PublicAddressError.malformedResponse) {
            try PublicAddressResponse.decode(Data("{\"ipVersion\":4,".utf8), family: .ipv4)
        }
        #expect(throws: PublicAddressError.malformedResponse) {
            try PublicAddressResponse.decode(Data("[]".utf8), family: .ipv4)
        }
        #expect(throws: PublicAddressError.malformedResponse) {
            try PublicAddressResponse.decode(Data(#"{"ipVersion":4}"#.utf8), family: .ipv4)
        }
    }

    @Test func rejectsTheWrongFamily() {
        #expect(throws: PublicAddressError.wrongFamily) {
            try PublicAddressResponse.decode(PublicAddressFixtures.ipv4, family: .ipv6)
        }
        #expect(throws: PublicAddressError.wrongFamily) {
            try PublicAddressResponse.decode(PublicAddressFixtures.ipv6, family: .ipv4)
        }
    }

    @Test(arguments: [
        (#"{"ipVersion":4,"ipAddress":"203.0.113.999"}"#, IPFamily.ipv4),
        (#"{"ipVersion":4,"ipAddress":"2001:db8::1"}"#, .ipv4),
        (#"{"ipVersion":6,"ipAddress":"203.0.113.7"}"#, .ipv6),
        (#"{"ipVersion":6,"ipAddress":"fe80::1%en0"}"#, .ipv6),
        (#"{"ipVersion":4,"ipAddress":"<script>"}"#, .ipv4),
        (#"{"ipVersion":4,"ipAddress":""}"#, .ipv4),
    ])
    func rejectsAnInvalidAddress(_ json: String, _ family: IPFamily) {
        #expect(throws: PublicAddressError.invalidAddress) {
            try PublicAddressResponse.decode(Data(json.utf8), family: family)
        }
    }

    @Test func capsLongTextAndDropsBadCodes() throws {
        let long = String(repeating: "x", count: 500)
        let json = """
            {"ipVersion":4,"ipAddress":"203.0.113.7","countryName":"\(long)","countryCode":"I1",\
            "regionName":"  ","asn":"AS12","asnOrganization":"\(long)","extra":{"nested":[1,2]}}
            """
        let info = try PublicAddressResponse.decode(Data(json.utf8), family: .ipv4)
        #expect(info.countryName?.count == PublicAddressResponse.maxTextLength)
        #expect(info.organization?.count == PublicAddressResponse.maxTextLength)
        #expect(info.countryCode == nil)
        #expect(info.regionName == nil)
        #expect(info.asn == nil)
    }

    @Test func acceptsANumericASNAndIgnoresWronglyTypedOptionalFields() throws {
        let json = #"{"ipVersion":4,"ipAddress":"203.0.113.7","asn":55836,"countryName":7,"countryCode":"in"}"#
        let info = try PublicAddressResponse.decode(Data(json.utf8), family: .ipv4)
        #expect(info.asn == "55836")
        #expect(info.countryName == nil)
        #expect(info.countryCode == "IN")
    }

    @Test func rejectsAnOversizedBody() {
        let body = Data(repeating: UInt8(ascii: " "), count: PublicAddressResponse.maxBodyBytes + 1)
        #expect(throws: PublicAddressError.malformedResponse) {
            try PublicAddressResponse.decode(body, family: .ipv4)
        }
    }
}
