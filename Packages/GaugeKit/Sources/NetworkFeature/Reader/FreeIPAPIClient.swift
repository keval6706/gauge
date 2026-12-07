import Foundation

/// Looks up the public address with one HTTPS request to freeipapi.com per family, over
/// ``ForcedFamilyHTTPS``.
///
/// The free tier needs no key and allows 60 requests a minute; Gauge sends at most two
/// per network, plus manual refreshes at most every 3 s.
public struct FreeIPAPIClient: PublicAddressProviding {
    /// The service's host.
    static let host = "free.freeipapi.com"
    /// The JSON endpoint, which describes the caller when given no address.
    static let path = "/api/v1/json"

    /// Creates the client.
    public init() {}

    /// The public address seen over `family`, with its location and provider.
    public func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        let body = try await ForcedFamilyHTTPS.get(host: Self.host, path: Self.path, over: family)
        return try PublicAddressResponse.decode(body, family: family)
    }
}
