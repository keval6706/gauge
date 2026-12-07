/// The hook for the user's own public-IP solution.
///
/// Gauge makes no network requests, so it can't look up the Mac's public address itself.
/// v1 ships ``NoPublicAddress``, which always answers `nil`, and the dropdown then shows no
/// "Public IP" row. To add one, write a type conforming to this protocol and inject it
/// through `NetworkMonitor.init(publicAddress:)`; the monitor asks it each time the dropdown
/// opens. Nothing else in the Network feature may make requests.
public protocol PublicAddressProviding: Sendable {
    /// The Mac's public IP address as text, or `nil` when it isn't known.
    func publicAddress() async -> String?
}

/// The v1 provider: always `nil`, and it makes no request.
public struct NoPublicAddress: PublicAddressProviding {
    /// Creates the provider.
    public init() {}

    /// Always `nil`.
    public func publicAddress() async -> String? { nil }
}
