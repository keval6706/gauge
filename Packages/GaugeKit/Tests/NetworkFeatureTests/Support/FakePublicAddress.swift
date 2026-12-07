import Foundation
import NetworkFeature
import os

/// A public-address client that answers from a fixed script and makes no request.
///
/// Thread-safe without `@unchecked Sendable`: the request log sits behind a lock.
final class FakePublicAddress: PublicAddressProviding {
    private let answers: OSAllocatedUnfairLock<[IPFamily: Result<PublicAddressInfo, PublicAddressError>]>
    private let log = OSAllocatedUnfairLock<[IPFamily]>(initialState: [])

    /// Answers each family from `answers`; a family without an answer fails as unreachable.
    init(_ answers: [IPFamily: Result<PublicAddressInfo, PublicAddressError>] = [:]) {
        self.answers = OSAllocatedUnfairLock(initialState: answers)
    }

    /// Answers both families with the documentation fixtures.
    static func both() -> FakePublicAddress {
        FakePublicAddress([.ipv4: .success(.fixtureV4), .ipv6: .success(.fixtureV6)])
    }

    /// Every family asked for so far, in order.
    var requests: [IPFamily] { log.withLock { $0 } }

    /// How many times `family` was asked for.
    func requestCount(_ family: IPFamily) -> Int { requests.filter { $0 == family }.count }

    /// Replaces the answer for `family`.
    func answer(_ family: IPFamily, with result: Result<PublicAddressInfo, PublicAddressError>) {
        answers.withLock { $0[family] = result }
    }

    func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        log.withLock { $0.append(family) }
        let answer = answers.withLock { $0[family] } ?? .failure(.connectionFailed)
        return try answer.get()
    }
}

extension PublicAddressInfo {
    /// The IPv4 fixture, with a documentation address in place of the real one.
    static let fixtureV4 = PublicAddressInfo(
        family: .ipv4, address: "203.0.113.7", countryCode: "IN", countryName: "India", regionName: "Maharashtra",
        asn: "55836", organization: "Reliance Jio Infocomm Limited")
    /// The IPv6 fixture, with a documentation address and a region that disagrees with IPv4's.
    static let fixtureV6 = PublicAddressInfo(
        family: .ipv6, address: "2001:db8::1", countryCode: "IN", countryName: "India", regionName: "Gujarat",
        asn: "55836", organization: "Reliance Jio Infocomm Limited")
}

/// The service's answers as recorded on a real Mac, with documentation addresses.
enum PublicAddressFixtures {
    static let ipv4 = Data(
        #"""
        {"ipVersion":4,"ipAddress":"203.0.113.7","latitude":19.1258,"longitude":73.0004,"countryName":"India",\#
        "countryCode":"IN","capital":"New Delhi","phoneCodes":[91],"timeZones":["Asia\/Kolkata"],"zipCode":"395005",\#
        "cityName":"Navi Mumbai (Ghansoli)","regionName":"Maharashtra","regionCode":null,"continent":"Asia",\#
        "continentCode":"AS","currencies":["INR"],"languages":["hi","en"],"asn":"55836",\#
        "asnOrganization":"Reliance Jio Infocomm Limited","isProxy":false}
        """#.utf8)

    static let ipv6 = Data(
        #"""
        {"ipVersion":6,"ipAddress":"2001:db8::1","latitude":21.17,"longitude":72.83,"countryName":"India",\#
        "countryCode":"IN","capital":"New Delhi","phoneCodes":[91],"timeZones":["Asia\/Kolkata"],"zipCode":"395005",\#
        "cityName":"Utrān","regionName":"Gujarat","regionCode":null,"continent":"Asia","continentCode":"AS",\#
        "currencies":["INR"],"languages":["hi","en"],"asn":"55836","asnOrganization":"Reliance Jio Infocomm Limited",\#
        "isProxy":false}
        """#.utf8)
}
