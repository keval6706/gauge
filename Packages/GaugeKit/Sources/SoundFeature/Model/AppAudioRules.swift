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

/// How the mixer treats an app.
enum AppAudioKind: Equatable, Sendable {
    /// Its volume and output can be changed.
    case normal
    /// It manages its own audio, so Gauge never touches it.
    case ownAudio
    /// A call app: left alone unless the user allows volume control for it.
    case callApp
}

/// The mixer's decisions, with no audio and no system calls.
enum AppAudioRules {
    /// The loudest an app can be set to: twice as loud, limited so it doesn't clip.
    static let maximumVolume = 2.0

    /// Whether `setting` needs the app's audio routed through Gauge: only then is it tapped,
    /// so apps the user never touched play exactly as before.
    static func needsRoute(_ setting: AppAudioSetting) -> Bool {
        setting.isMuted || !AudioVolumeCurve.isUnity(setting.volume) || setting.outputUID != nil
    }

    /// The gain to apply: 0 when muted, else the volume on the mixer's curve (the slider position
    /// squared, so 50% is −12 dB and 200% is +12 dB).
    static func gain(_ setting: AppAudioSetting) -> Float {
        setting.isMuted ? 0 : AudioVolumeCurve.gain(position: setting.volume)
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

    /// How the mixer treats an app with bundle id `id` and name `name`.
    static func kind(id: String, name: String) -> AppAudioKind {
        let lowered = id.lowercased()
        if ownAudioPrefixes.contains(where: lowered.hasPrefix) || ownAudioNames.contains(name.lowercased()) {
            return .ownAudio
        }
        if callAppPrefixes.contains(where: lowered.hasPrefix) { return .callApp }
        return .normal
    }

    /// Apps that run their own audio engine: pro-audio hosts, whose low-latency routing a tap
    /// would break, and Zoom, whose echo cancellation a tap would defeat.
    static let ownAudioPrefixes = [
        "com.apple.logic", "com.apple.garageband", "com.apple.mainstage", "com.ableton.", "com.avid.",
        "com.cockos.", "com.steinberg.", "com.presonus.", "com.bitwig.", "com.image-line.", "com.motu.",
        "com.fender.", "us.zoom.",
    ]
    /// Names Zoom runs under without its bundle id (a helper that plays for it).
    static let ownAudioNames: Set<String> = ["zoom", "zoom.us", "zoom workplace"]
    /// Call apps that leave their own audio out of what they share; a tap plays it back from
    /// another process, so the people on the call hear an echo. Left alone unless allowed.
    static let callAppPrefixes = ["com.hnc.discord", "com.microsoft.teams"]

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
