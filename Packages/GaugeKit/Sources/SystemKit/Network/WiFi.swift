// Hand-written over CoreWLAN: the framework is the public way to read Wi-Fi link state.
import CoreWLAN

/// The Wi-Fi interface's link state at one instant.
public struct WiFiState: Sendable, Equatable {
    /// A Wi-Fi frequency band.
    public enum Band: Sendable {
        // swift-format-ignore: AlwaysUseLowerCamelCase
        /// The 2.4 GHz band.
        case ghz2_4  // swiftlint:disable:this identifier_name
        /// The 5 GHz band.
        case ghz5
        /// The 6 GHz band.
        case ghz6
    }

    /// The BSD name of the Wi-Fi interface, for example "en0".
    public var interfaceName: String
    /// Whether the Wi-Fi radio is on.
    public var isPoweredOn: Bool
    /// The network name; `nil` when not associated or when the app lacks Location permission.
    public var ssid: String?
    /// Received signal strength in dBm; `nil` when not associated.
    public var rssi: Int?
    /// The current transmit rate in Mbps; `nil` when not associated.
    public var transmitRateMbps: Double?
    /// The channel number; `nil` when not associated.
    public var channel: Int?
    /// The channel's band; `nil` when not associated or unknown.
    public var band: Band?

    /// Creates a Wi-Fi state.
    public init(
        interfaceName: String, isPoweredOn: Bool, ssid: String?, rssi: Int?, transmitRateMbps: Double?,
        channel: Int?, band: Band?
    ) {
        self.interfaceName = interfaceName
        self.isPoweredOn = isPoweredOn
        self.ssid = ssid
        self.rssi = rssi
        self.transmitRateMbps = transmitRateMbps
        self.channel = channel
        self.band = band
    }
}

/// Reads the Wi-Fi interface through CoreWLAN.
///
/// Purely local, and it never touches CoreLocation: without Location permission
/// `ssid` is simply `nil` on macOS 14 and later.
public enum WiFi {
    /// The Wi-Fi interface's state, or `nil` when the Mac has no Wi-Fi interface.
    public static func current() -> WiFiState? {
        guard let interface = CWWiFiClient.shared().interface(), let name = interface.interfaceName,
            !name.isEmpty
        else { return nil }
        let channel = interface.wlanChannel()
        let rate = interface.transmitRate()
        return WiFiState(
            interfaceName: name, isPoweredOn: interface.powerOn(), ssid: interface.ssid(),
            rssi: normalizedRSSI(interface.rssiValue()), transmitRateMbps: rate > 0 ? rate : nil,
            channel: channel.map(\.channelNumber), band: channel.flatMap { band(of: $0.channelBand) })
    }

    /// `raw` as dBm, or `nil` for 0, which CoreWLAN reports when not associated.
    static func normalizedRSSI(_ raw: Int) -> Int? {
        raw == 0 ? nil : raw
    }

    private static func band(of band: CWChannelBand) -> WiFiState.Band? {
        switch band {
        case .band2GHz: .ghz2_4
        case .band5GHz: .ghz5
        case .band6GHz: .ghz6
        default: nil
        }
    }
}
