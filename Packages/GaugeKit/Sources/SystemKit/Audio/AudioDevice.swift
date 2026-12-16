import CoreAudio

/// Which side of a device: what it plays or what it records.
public enum AudioScope: Sendable, Equatable {
    case output
    case input

    var propertyScope: AudioObjectPropertyScope {
        switch self {
        case .output: kAudioObjectPropertyScopeOutput
        case .input: kAudioObjectPropertyScopeInput
        }
    }

    var defaultDeviceSelector: AudioObjectPropertySelector {
        switch self {
        case .output: kAudioHardwarePropertyDefaultOutputDevice
        case .input: kAudioHardwarePropertyDefaultInputDevice
        }
    }
}

/// How a device is connected, from `kAudioDevicePropertyTransportType`.
public enum AudioTransport: Sendable, Equatable {
    case builtIn
    case usb
    case bluetooth
    case airPlay
    case hdmi
    case displayPort
    case thunderbolt
    case virtual
    case aggregate
    case other

    /// The transport for a Core Audio transport type code.
    public init(code: UInt32) {
        switch code {
        case kAudioDeviceTransportTypeBuiltIn: self = .builtIn
        case kAudioDeviceTransportTypeUSB: self = .usb
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: self = .bluetooth
        case kAudioDeviceTransportTypeAirPlay: self = .airPlay
        case kAudioDeviceTransportTypeHDMI: self = .hdmi
        case kAudioDeviceTransportTypeDisplayPort: self = .displayPort
        case kAudioDeviceTransportTypeThunderbolt: self = .thunderbolt
        case kAudioDeviceTransportTypeVirtual: self = .virtual
        case kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeAutoAggregate: self = .aggregate
        default: self = .other
        }
    }
}

/// An audio device as the system lists it.
public struct AudioDevice: Sendable, Equatable, Identifiable {
    /// The Core Audio object id; valid until the device goes away.
    public let id: AudioObjectID
    /// The persistent unique id, the same across launches and reconnections.
    public let uid: String
    /// The name macOS shows, for example "MacBook Pro Speakers".
    public let name: String
    /// How it is connected.
    public let transport: AudioTransport
    /// Whether it has output streams (can play).
    public let hasOutput: Bool
    /// Whether it has input streams (can record).
    public let hasInput: Bool

    /// Creates a device description.
    public init(
        id: AudioObjectID, uid: String, name: String, transport: AudioTransport, hasOutput: Bool, hasInput: Bool
    ) {
        self.id = id
        self.uid = uid
        self.name = name
        self.transport = transport
        self.hasOutput = hasOutput
        self.hasInput = hasInput
    }
}

/// The built-in output's data source code for headphones (`'hdpn'`), as reported by
/// `kAudioDevicePropertyDataSource` while headphones are plugged into the jack.
public let audioDataSourceHeadphones: UInt32 = 0x6864_706E
