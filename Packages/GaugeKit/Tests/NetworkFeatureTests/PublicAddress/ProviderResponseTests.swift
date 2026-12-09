import Foundation
import Testing
import os

@testable import NetworkFeature

/// A transport that answers every GET with one recorded raw HTTP response, or an error,
/// and logs what was asked. Nothing is sent.
final class RecordedTransport: HTTPSFetching {
    struct Request: Equatable {
        let host: String
        let path: String
        let family: IPFamily
    }

    private let answer: Result<Data, PublicAddressError>
    private let log = OSAllocatedUnfairLock<[Request]>(initialState: [])

    init(status: String = "200 OK", body: String) {
        let text = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nConnection: close\r\n\r\n\(body)"
        answer = .success(Data(text.utf8))
    }

    init(failing error: PublicAddressError) {
        answer = .failure(error)
    }

    var requests: [Request] { log.withLock { $0 } }

    func fetch(host: String, path: String, over family: IPFamily) async throws(PublicAddressError) -> Data {
        log.withLock { $0.append(Request(host: host, path: path, family: family)) }
        return try answer.get()
    }
}

private let freeIPAPIBody = String(bytes: PublicAddressFixtures.ipv4, encoding: .utf8) ?? ""
private let ipinfoBody = """
    {"ip":"203.0.113.7","hostname":"example.net","city":"Wellington","region":"Wellington",\
    "country":"NZ","loc":"-41.2,174.7","org":"AS64500 Example Networks","postal":"6011",\
    "timezone":"Pacific/Auckland","readme":"https://ipinfo.io/missingauth"}
    """
private let ipifyBody = #"{"ip":"203.0.113.7"}"#

@Suite struct ProviderResponseTests {
    // MARK: Good answers

    @Test func freeIPAPIReadsAddressAndLocation() async throws {
        let transport = RecordedTransport(body: freeIPAPIBody)
        let info = try await FreeIPAPIClient(transport: transport).lookUp(.ipv4)
        #expect(info == .fixtureV4)
        #expect(transport.requests == [.init(host: "free.freeipapi.com", path: "/api/v1/json", family: .ipv4)])
    }

    @Test func ipinfoReadsAddressCountryRegionAndOperator() async throws {
        let transport = RecordedTransport(body: ipinfoBody)
        let info = try await IPInfoClient(transport: transport).lookUp(.ipv4)
        #expect(info.address == "203.0.113.7")
        #expect(info.countryCode == "NZ")
        #expect(info.countryName != nil)
        #expect(info.regionName == "Wellington")
        #expect(info.asn == "64500")
        #expect(info.organization == "Example Networks")
        #expect(transport.requests == [.init(host: "ipinfo.io", path: "/json", family: .ipv4)])
    }

    @Test func ipinfoAsksItsIPv6HostOverIPv6() async throws {
        let transport = RecordedTransport(body: #"{"ip":"2001:db8::1"}"#)
        let info = try await IPInfoClient(transport: transport).lookUp(.ipv6)
        #expect(info.address == "2001:db8::1")
        #expect(transport.requests == [.init(host: "v6.ipinfo.io", path: "/json", family: .ipv6)])
    }

    @Test func ipifyReadsTheAddressAlone() async throws {
        let transport = RecordedTransport(body: ipifyBody)
        let info = try await IpifyClient(transport: transport).lookUp(.ipv4)
        #expect(info.address == "203.0.113.7")
        #expect(info.countryCode == nil)
        #expect(transport.requests == [.init(host: "api64.ipify.org", path: "/?format=json", family: .ipv4)])
    }

    // MARK: Missing fields

    @Test func ipinfoWithoutOptionalFieldsKeepsTheAddress() async throws {
        let body = #"{"ip":"203.0.113.7","country":"N1","org":7}"#
        let info = try await IPInfoClient(transport: RecordedTransport(body: body)).lookUp(.ipv4)
        #expect(info.address == "203.0.113.7")
        #expect(info.countryCode == nil)
        #expect(info.countryName == nil)
        #expect(info.organization == nil)
    }

    @Test func anOperatorWithoutANumberIsAllName() {
        #expect(IPInfoResponse.operatorParts("Example Networks") == (nil, "Example Networks"))
        #expect(IPInfoResponse.operatorParts("AS64500") == ("64500", nil))
        #expect(IPInfoResponse.operatorParts(nil) == (nil, nil))
    }

    @Test(arguments: [#"{}"#, #"{"country":"NZ"}"#, #"{"ip":7}"#])
    func answersWithoutAnAddressAreMalformed(body: String) async {
        for client in clients(body) {
            await #expect(throws: PublicAddressError.malformedResponse) { try await client.lookUp(.ipv4) }
        }
    }

    // MARK: Malformed answers

    @Test(arguments: ["not json", "[1,2]", ""])
    func malformedBodiesAreRejected(body: String) async {
        for client in clients(body) {
            await #expect(throws: PublicAddressError.malformedResponse) { try await client.lookUp(.ipv4) }
        }
    }

    @Test func anAddressOfTheWrongFamilyIsRejected() async {
        let ipinfo = IPInfoClient(transport: RecordedTransport(body: ipinfoBody))
        await #expect(throws: PublicAddressError.invalidAddress) { try await ipinfo.lookUp(.ipv6) }
        let ipify = IpifyClient(transport: RecordedTransport(body: ipifyBody))
        await #expect(throws: PublicAddressError.invalidAddress) { try await ipify.lookUp(.ipv6) }
    }

    // MARK: HTTP errors

    @Test func rateLimitingIsReported() async {
        for client in clients(#"{"error":"rate limited"}"#, status: "429 Too Many Requests") {
            await #expect(throws: PublicAddressError.rateLimited) { try await client.lookUp(.ipv4) }
        }
    }

    @Test func otherStatusesAreReported() async {
        for client in clients("oops", status: "503 Service Unavailable") {
            await #expect(throws: PublicAddressError.httpStatus(503)) { try await client.lookUp(.ipv4) }
        }
    }

    @Test func connectionFailuresPassThrough() async {
        let transport = RecordedTransport(failing: .timedOut)
        let clients: [any PublicAddressProviding] = [
            FreeIPAPIClient(transport: transport), IPInfoClient(transport: transport),
            IpifyClient(transport: transport),
        ]
        for client in clients {
            await #expect(throws: PublicAddressError.timedOut) { try await client.lookUp(.ipv4) }
        }
    }

    // MARK: Services

    @Test func eachServiceIsNamedAndOnlyIpifyLacksALocation() {
        #expect(PublicAddressService.allCases.map(\.name) == ["freeipapi.com", "ipinfo.io", "ipify.org"])
        #expect(PublicAddressService.allCases.map(\.reportsLocation) == [true, true, false])
        #expect(PublicAddressService.allCases.map(\.rawValue) == ["freeipapi", "ipinfo", "ipify"])
    }

    private func clients(_ body: String, status: String = "200 OK") -> [any PublicAddressProviding] {
        let transport = RecordedTransport(status: status, body: body)
        return [
            FreeIPAPIClient(transport: transport), IPInfoClient(transport: transport),
            IpifyClient(transport: transport),
        ]
    }
}
