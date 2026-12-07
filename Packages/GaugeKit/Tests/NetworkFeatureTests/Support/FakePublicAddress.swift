import NetworkFeature

/// A public-address provider that answers with a fixed address and makes no request.
struct FakePublicAddress: PublicAddressProviding {
    let address: String?

    init(_ address: String?) {
        self.address = address
    }

    func publicAddress() async -> String? { address }
}
