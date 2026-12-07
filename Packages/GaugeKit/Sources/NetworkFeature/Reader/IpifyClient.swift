import Foundation

/// Looks up the public address alone with one HTTPS request to api64.ipify.org.
///
/// Used only for IPv6, and only when freeipapi.com can't answer over IPv6 (see
/// ``FallbackPublicAddress``). It reports no location or provider.
public struct IpifyClient: PublicAddressProviding {
    /// The service's host, which answers over both families.
    static let host = "api64.ipify.org"
    /// The JSON form of the answer, `{"ip":"…"}`.
    static let path = "/?format=json"

    /// Creates the client.
    public init() {}

    /// The public address seen over `family`, without location or provider.
    public func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        let body = try await ForcedFamilyHTTPS.get(host: Self.host, path: Self.path, over: family)
        return try IpifyResponse.decode(body, family: family)
    }
}

/// Decodes and validates ipify's `{"ip":"…"}` answer, which is untrusted input.
enum IpifyResponse {
    private struct Payload: Decodable {
        let ip: String  // swiftlint:disable:this identifier_name
    }

    /// The address in `data`, which must be a valid address of `family`.
    static func decode(_ data: Data, family: IPFamily) throws(PublicAddressError) -> PublicAddressInfo {
        guard data.count <= PublicAddressResponse.maxBodyBytes,
            let payload = try? JSONDecoder().decode(Payload.self, from: data)
        else { throw .malformedResponse }
        guard family.parses(payload.ip) else { throw .invalidAddress }
        return PublicAddressInfo(
            family: family, address: payload.ip, countryCode: nil, countryName: nil, regionName: nil, asn: nil,
            organization: nil)
    }
}

/// Asks `primary` for each family and, when its IPv6 lookup fails, `ipv6Fallback` for the
/// IPv6 address alone. A lookup fails only when every source it may use fails, and then
/// with the primary's error.
public struct FallbackPublicAddress: PublicAddressProviding {
    private let primary: any PublicAddressProviding
    private let ipv6Fallback: any PublicAddressProviding

    /// The app's provider: freeipapi.com, with api64.ipify.org for IPv6 when it can't answer.
    public static let standard = FallbackPublicAddress(primary: FreeIPAPIClient(), ipv6Fallback: IpifyClient())

    /// Creates the provider.
    public init(primary: any PublicAddressProviding, ipv6Fallback: any PublicAddressProviding) {
        self.primary = primary
        self.ipv6Fallback = ipv6Fallback
    }

    /// The primary's answer, or for IPv6 the fallback's when the primary fails.
    public func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        do {
            return try await primary.lookUp(family)
        } catch {
            guard family == .ipv6, !Task.isCancelled else { throw error }
            guard let fallback = try? await ipv6Fallback.lookUp(family) else { throw error }
            return fallback
        }
    }
}
