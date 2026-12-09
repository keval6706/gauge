import Foundation

/// Looks up the public address with one HTTPS request to freeipapi.com per family, over
/// ``ForcedFamilyHTTPS``.
///
/// - Terms: https://freeipapi.com/terms (free tier, no key, no sign-up).
/// - Limit: 60 requests a minute per address. Gauge sends two every 10 minutes and after a
///   network change, plus manual refreshes at most every 3 s.
/// - Sent: a GET for `/api/v1/json` with only `Host`, `Connection` and `Accept` headers; the
///   service sees the Mac's public address, as with any connection.
/// - Answers: the address with its country, region and network operator.
public struct FreeIPAPIClient: PublicAddressProviding {
    /// The service's host.
    static let host = "free.freeipapi.com"
    /// The JSON endpoint, which describes the caller when given no address.
    static let path = "/api/v1/json"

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
        let body = try await transport.get(host: Self.host, path: Self.path, over: family)
        return try PublicAddressResponse.decode(body, family: family)
    }
}
