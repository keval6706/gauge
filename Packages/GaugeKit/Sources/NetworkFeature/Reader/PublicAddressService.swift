import Foundation

/// The service the public address is asked of, chosen in Network Options.
///
/// Each client's doc comment records the service's terms, rate limit and what is sent.
/// ip-api.com is deliberately not offered (see ``IPInfoClient``). Stored raw values never change.
public enum PublicAddressService: String, CaseIterable, Sendable {
    /// freeipapi.com: address and location, with api64.ipify.org for IPv6 when it can't answer.
    case freeIPAPI = "freeipapi"
    /// ipinfo.io, without a token: address and location.
    case ipinfo
    /// ipify.org: the address alone.
    case ipify

    /// The service's name as the footnotes write it, for example "freeipapi.com". Not localized.
    var name: String {
        switch self {
        case .freeIPAPI: "freeipapi.com"
        case .ipinfo: "ipinfo.io"
        case .ipify: "ipify.org"
        }
    }

    /// Whether the service reports where the address is.
    var reportsLocation: Bool { self != .ipify }

    /// The app's client for the service.
    func makeProvider() -> any PublicAddressProviding {
        switch self {
        case .freeIPAPI: FallbackPublicAddress.standard
        case .ipinfo: IPInfoClient()
        case .ipify: IpifyClient()
        }
    }
}
