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
        static let cycleOutputs = "sound.cycleOutputs"
        static let finerVolumeSteps = "sound.finerVolumeSteps"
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

    /// The outputs Next Sound Output moves between, by uid; empty for every output.
    var cycleOutputs: [String] {
        didSet { defaults.set(cycleOutputs, forKey: Key.cycleOutputs) }
    }

    /// Whether the volume keys move in quarter steps (needs Accessibility permission).
    var finerVolumeSteps: Bool {
        didSet {
            defaults.set(finerVolumeSteps, forKey: Key.finerVolumeSteps)
            onFinerVolumeStepsChanged?()
        }
    }

    /// Whether finer steps are on but macOS hasn't allowed Gauge to change the keys.
    var volumeKeysNeedPermission = false

    /// Called when ``finerVolumeSteps`` changes.
    @ObservationIgnored var onFinerVolumeStepsChanged: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lowersOnHeadphonesDisconnect = defaults.flag(forKey: Key.lowersOnHeadphonesDisconnect, default: false)
        let saved = defaults.object(forKey: Key.disconnectVolume) as? Double
        disconnectVolume = min(max(saved ?? Self.defaultDisconnectVolume, 0), 1)
        cycleOutputs = defaults.stringArray(forKey: Key.cycleOutputs) ?? []
        finerVolumeSteps = defaults.flag(forKey: Key.finerVolumeSteps, default: false)
    }
}
