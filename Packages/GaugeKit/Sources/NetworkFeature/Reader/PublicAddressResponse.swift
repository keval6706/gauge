import Foundation

/// Decodes and validates freeipapi.com's JSON answer, which is untrusted input.
///
/// The address must parse as the family asked for and `ipVersion` must match it. Text
/// fields are trimmed and capped, malformed optional fields are dropped, and unknown
/// fields are ignored.
enum PublicAddressResponse {
    /// The largest body accepted; a real answer is under 1 KB.
    static let maxBodyBytes = 16_384
    /// The longest text kept for a name; longer text is cut.
    static let maxTextLength = 100
    /// The most digits an autonomous system number has (32 bits).
    private static let maxASNDigits = 10

    /// The validated information in `data`, which answered a request over `family`.
    static func decode(_ data: Data, family: IPFamily) throws(PublicAddressError) -> PublicAddressInfo {
        guard data.count <= maxBodyBytes,
            let payload = try? JSONDecoder().decode(FreeIPAPIPayload.self, from: data)
        else { throw .malformedResponse }
        guard payload.ipVersion == family.version else { throw .wrongFamily }
        guard family.parses(payload.ipAddress) else { throw .invalidAddress }
        return PublicAddressInfo(
            family: family, address: payload.ipAddress, countryCode: countryCode(payload.countryCode),
            countryName: capped(payload.countryName), regionName: capped(payload.regionName),
            asn: asn(payload.asn), organization: capped(payload.asnOrganization))
    }

    /// `text` trimmed, without control characters and cut to ``maxTextLength``; `nil` if empty.
    static func capped(_ text: String?) -> String? {
        guard let text else { return nil }
        let scalars = text.unicodeScalars.filter { $0.properties.generalCategory != .control }
        let printable = String(String.UnicodeScalarView(scalars))
        let trimmed = printable.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(maxTextLength))
    }

    /// Two ASCII letters in upper case, or `nil`.
    private static func countryCode(_ text: String?) -> String? {
        guard let text, text.count == 2, text.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        return text.uppercased()
    }

    /// Up to ten ASCII digits, or `nil`.
    private static func asn(_ text: String?) -> String? {
        guard let text, (1...maxASNDigits).contains(text.count), text.allSatisfy({ $0.isASCII && $0.isNumber })
        else { return nil }
        return text
    }
}

/// The fields Gauge uses. Every other field in the answer is ignored.
private struct FreeIPAPIPayload: Decodable {
    let ipVersion: Int
    let ipAddress: String
    let countryCode: String?
    let countryName: String?
    let regionName: String?
    let asn: String?
    let asnOrganization: String?

    private enum CodingKeys: String, CodingKey {
        case ipVersion, ipAddress, countryCode, countryName, regionName, asn, asnOrganization
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ipVersion = try container.decode(Int.self, forKey: .ipVersion)
        ipAddress = try container.decode(String.self, forKey: .ipAddress)
        countryCode = Self.text(container, .countryCode)
        countryName = Self.text(container, .countryName)
        regionName = Self.text(container, .regionName)
        asnOrganization = Self.text(container, .asnOrganization)
        // The service sends the number as a string; accept a JSON number too.
        let number = (try? container.decodeIfPresent(Int.self, forKey: .asn)) ?? nil
        asn = Self.text(container, .asn) ?? number.map(String.init)
    }

    /// An optional string, or `nil` when it is missing, null or not a string.
    private static func text(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> String? {
        (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil
    }
}
