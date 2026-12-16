import Foundation
import GaugeCore
import Observation

/// The Sound page's options, saved in `UserDefaults`.
@MainActor
@Observable
final class SoundPreferences {
    private enum Key {
        static let lowersOnHeadphonesDisconnect = "sound.lowerOnHeadphonesDisconnect"
        static let disconnectVolume = "sound.disconnectVolume"
    }

    /// The volume headphones disconnecting lowers to when nothing was saved: 25%.
    static let defaultDisconnectVolume = 0.25

    /// Whether disconnecting headphones lowers the volume, so the speakers don't blare.
    var lowersOnHeadphonesDisconnect: Bool {
        didSet { defaults.set(lowersOnHeadphonesDisconnect, forKey: Key.lowersOnHeadphonesDisconnect) }
    }

    /// The volume it lowers to, 0...1.
    var disconnectVolume: Double {
        didSet { defaults.set(disconnectVolume, forKey: Key.disconnectVolume) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lowersOnHeadphonesDisconnect = defaults.flag(forKey: Key.lowersOnHeadphonesDisconnect, default: false)
        let saved = defaults.object(forKey: Key.disconnectVolume) as? Double
        disconnectVolume = min(max(saved ?? Self.defaultDisconnectVolume, 0), 1)
    }
}
