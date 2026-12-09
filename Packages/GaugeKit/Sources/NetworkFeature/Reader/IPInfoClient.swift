import Foundation

/// Looks up the public address with one HTTPS request to ipinfo.io per family, without an
/// account or token.
///
/// - Terms: https://ipinfo.io/terms-of-service. Without a token the legacy public API
///   answers up to 1,000 requests a day per public address (shared by everyone behind
///   it), then HTTP 429; Gauge sends at most two every 10 minutes and after a network
///   change, about 300 a day.
/// - Hosts: `ipinfo.io` answers over IPv4 only; `v6.ipinfo.io` over IPv6 only.
/// - Sent: a GET for `/json` with only `Host`, `Connection` and `Accept` headers.
/// - Answers: the address with its country code, region and network operator ("AS15169 Google LLC").
///
/// ip-api.com is not offered: its free tier is HTTP only, which App Transport Security
/// blocks and which would send the answer, the user's address and location, in clear text.
public struct IPInfoClient: PublicAddressProviding {
    /// The host that answers over IPv4.
    static let ipv4Host = "ipinfo.io"
    /// The host that answers over IPv6.
    static let ipv6Host = "v6.ipinfo.io"
    /// The JSON endpoint, which describes the caller when given no address.
    static let path = "/json"

    private let transport: any HTTPSFetching

    /// Creates the client.
    public init() {
        self.init(transport: ForcedFamilyHTTPS())
    }

    /// Creates the client over `transport`; tests answer with recorded responses.
    init(transport: any HTTPSFetching) {
        self.transport = transport
    }

    /// The public address seen over `family`, with its location and provider.
    public func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        let host = family == .ipv4 ? Self.ipv4Host : Self.ipv6Host
        let body = try await transport.get(host: host, path: Self.path, over: family)
        return try IPInfoResponse.decode(body, family: family)
    }
}

/// Decodes and validates ipinfo.io's JSON answer, which is untrusted input.
///
/// The address must parse as the family asked for. The country name isn't sent, so it is
/// the system's name for the country code; `org` ("AS15169 Google LLC") is split into the
/// number and the operator. Malformed optional fields are dropped, unknown ones ignored.
enum IPInfoResponse {
    /// The validated information in `data`, which answered a request over `family`.
    static func decode(
        _ data: Data, family: IPFamily, locale: Locale = .autoupdatingCurrent
    ) throws(PublicAddressError) -> PublicAddressInfo {
        guard data.count <= PublicAddressResponse.maxBodyBytes,
            let payload = try? JSONDecoder().decode(IPInfoPayload.self, from: data)
        else { throw .malformedResponse }
        guard family.parses(payload.ip) else { throw .invalidAddress }
        let code = PublicAddressResponse.countryCode(payload.country)
        let (asn, organization) = operatorParts(payload.org)
        return PublicAddressInfo(
            family: family, address: payload.ip, countryCode: code,
            countryName: code.flatMap { locale.localizedString(forRegionCode: $0) },
            regionName: PublicAddressResponse.capped(payload.region), asn: asn, organization: organization)
    }

    /// "AS15169 Google LLC" as ("15169", "Google LLC"); text without an AS number is all operator.
    static func operatorParts(_ text: String?) -> (asn: String?, organization: String?) {
        guard let text = PublicAddressResponse.capped(text) else { return (nil, nil) }
        let parts = text.split(separator: " ", maxSplits: 1)
        guard let first = parts.first, first.hasPrefix("AS"),
            let asn = PublicAddressResponse.asn(String(first.dropFirst(2)))
        else { return (nil, text) }
        return (asn, parts.count > 1 ? PublicAddressResponse.capped(String(parts[1])) : nil)
    }
}

/// The fields Gauge uses. Every other field in the answer is ignored.
private struct IPInfoPayload: Decodable {
    let ip: String  // swiftlint:disable:this identifier_name
    let country: String?
    let region: String?
    let org: String?

    private enum CodingKeys: String, CodingKey {
        case ip, country, region, org  // swiftlint:disable:this identifier_name
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ip = try container.decode(String.self, forKey: .ip)
        country = (try? container.decodeIfPresent(String.self, forKey: .country)) ?? nil
        region = (try? container.decodeIfPresent(String.self, forKey: .region)) ?? nil
        org = (try? container.decodeIfPresent(String.self, forKey: .org)) ?? nil
    }
}
