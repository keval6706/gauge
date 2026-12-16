import Foundation
import SystemKit

/// What the user set for one app in the mixer, saved by the app's bundle id.
struct AppAudioSetting: Codable, Equatable, Sendable {
    /// 0 (silent) to 2 (twice as loud); 1 is unchanged.
    var volume: Double = 1
    /// Whether the app is muted here.
    var isMuted = false
    /// The output's uid, or nil to follow the default output.
    var outputUID: String?

    /// The setting of an app never changed.
    static let standard = AppAudioSetting()
}

/// The mixer's decisions, with no audio and no system calls.
enum AppAudioRules {
    /// The loudest an app can be set to: twice as loud, limited so it doesn't clip.
    static let maximumVolume = 2.0

    /// Whether `setting` needs the app's audio routed through Gauge: only then is it tapped,
    /// so apps the user never touched play exactly as before.
    static func needsRoute(_ setting: AppAudioSetting) -> Bool {
        setting.isMuted || abs(setting.volume - 1) > 0.001 || setting.outputUID != nil
    }

    /// The gain to apply: 0 when muted, else the volume within 0...2.
    static func gain(_ setting: AppAudioSetting) -> Float {
        setting.isMuted ? 0 : Float(min(max(setting.volume, 0), maximumVolume))
    }

    /// The output to play through: the chosen one while it is connected, else the default.
    static func output(for setting: AppAudioSetting, connected: Set<String>, defaultUID: String?) -> String? {
        if let chosen = setting.outputUID, connected.contains(chosen) { return chosen }
        return defaultUID
    }

    /// `volume` as a whole percent, past 100% too: "140%".
    static func percentText(_ volume: Double, locale: Locale = .autoupdatingCurrent) -> String {
        let clamped = min(max(volume.isFinite ? volume : 0, 0), maximumVolume)
        return clamped.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    /// Whether an app manages its own audio, so Gauge leaves it alone: everything it plays goes
    /// to devices that are private (not in the device list, such as the one macOS makes for a
    /// call's echo cancellation) or virtual or aggregate, unless that is the default output the
    /// user chose. Routing such an app would break its echo cancellation or bypass its own
    /// output; an app with no output devices known isn't counted.
    static func managesOwnAudio(
        outputDeviceIDs: [UInt32], listed: [UInt32: AudioTransport], defaultID: UInt32?
    ) -> Bool {
        guard !outputDeviceIDs.isEmpty else { return false }
        return outputDeviceIDs.allSatisfy { id in
            guard let transport = listed[id] else { return true }
            return id != defaultID && (transport == .virtual || transport == .aggregate)
        }
    }

    /// Whether `volume` is a boost past 100%.
    static func isBoosted(_ volume: Double) -> Bool { volume > 1.005 }

    /// The order the mixer lists apps in: pinned apps first in the order they were pinned,
    /// then the rest by name.
    static func ordered<App>(
        _ apps: [App], id: (App) -> String, name: (App) -> String, pinned: [String]
    ) -> [App] {
        let rank = Dictionary(pinned.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return apps.sorted { lhs, rhs in
            switch (rank[id(lhs)], rank[id(rhs)]) {
            case (let left?, let right?): left < right
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): name(lhs).localizedStandardCompare(name(rhs)) == .orderedAscending
            }
        }
    }
}
