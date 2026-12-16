import CoreAudio
import Foundation
import SystemKit

/// What the Sound module needs to know about the output in use, to tell when headphones go.
struct SoundOutputState: Equatable, Sendable {
    /// The output's persistent uid.
    let uid: String
    /// Whether it is headphones: the jack on the built-in output, or a Bluetooth device.
    let isHeadphones: Bool
}

/// The Sound module's decisions, with no devices and no system calls.
enum SoundRules {
    /// The output after `currentUID` in `outputs`, wrapping round; the first when the current
    /// one isn't listed; nil with no other output to switch to.
    ///
    /// With a `cycle` (uids the user picked), only connected outputs in it take part, in list
    /// order; an empty cycle means every output. Nil also when the only one is already playing.
    static func nextOutput(
        after currentUID: String?, in outputs: [AudioDevice], cycle: [String] = []
    ) -> AudioDevice? {
        let picked = cycle.isEmpty ? outputs : outputs.filter { cycle.contains($0.uid) }
        guard !picked.isEmpty else { return nil }
        guard let index = picked.firstIndex(where: { $0.uid == currentUID }) else { return picked.first }
        guard picked.count > 1 else { return nil }
        return picked[(index + 1) % picked.count]
    }

    /// Whether headphones were just disconnected: the output was headphones, and now either
    /// the same device isn't (the jack was unplugged) or that device has gone from the list
    /// (a Bluetooth headset turned off). Switching away on purpose to another device that is
    /// still connected doesn't count.
    static func headphonesDisconnected(
        previous: SoundOutputState?, current: SoundOutputState?, connectedUIDs: Set<String>
    ) -> Bool {
        guard let previous, previous.isHeadphones else { return false }
        if let current, current.uid == previous.uid { return !current.isHeadphones }
        return !connectedUIDs.contains(previous.uid)
    }

    /// Whether an output is headphones.
    ///
    /// What its streams connect to decides first: headphones are, a speaker isn't. Otherwise its
    /// name, uid and current data source (the built-in output's jack reports "Headphones") are
    /// matched against words headphones go by. Bluetooth alone doesn't count: a Bluetooth
    /// speaker is no headset.
    static func isHeadphones(
        name: String, uid: String, dataSource: UInt32?, dataSourceName: String?, terminalTypes: [UInt32]
    ) -> Bool {
        if terminalTypes.contains(kAudioStreamTerminalTypeHeadphones) { return true }
        let speakers = [
            kAudioStreamTerminalTypeSpeaker, kAudioStreamTerminalTypeLFESpeaker,
            kAudioStreamTerminalTypeReceiverSpeaker,
        ]
        if terminalTypes.contains(where: speakers.contains) { return false }
        if dataSource == audioDataSourceHeadphones { return true }
        let text = [name, uid, dataSourceName ?? ""].joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return headphoneWords.contains { text.contains($0) }
    }

    /// Words in an output's name that mean headphones.
    static let headphoneWords = [
        "headphone", "headset", "earphone", "earbud", "airpod", "earpod", "galaxy buds", "pixel buds", "beats",
        "bose qc", "sony wh", "sony wf", "jabra", "soundcore",
    ]

    /// Whether `device` is a display's audio, whose speakers may take a DDC volume.
    static func isDisplay(_ device: AudioDevice) -> Bool {
        [.hdmi, .displayPort, .thunderbolt].contains(device.transport)
    }

    /// The speaker symbol for a volume: crossed out when muted or silent, else one to three waves.
    static func speakerSymbol(volume: Float?, isMuted: Bool) -> String {
        guard !isMuted, let volume, volume > 0 else { return "speaker.slash.fill" }
        if volume < 1 / 3 { return "speaker.wave.1.fill" }
        if volume < 2 / 3 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    /// The SF Symbol for an output device's row.
    static func deviceSymbol(_ device: AudioDevice, isHeadphones: Bool) -> String {
        if isHeadphones { return "headphones" }
        switch device.transport {
        case .airPlay: return "airplayaudio"
        case .hdmi, .displayPort, .thunderbolt: return "display"
        case .bluetooth: return "hifispeaker.fill"
        case .virtual, .aggregate: return "waveform"
        default: return "speaker.wave.2.fill"
        }
    }

    /// The SF Symbol for an input device's row.
    static func inputSymbol(_ device: AudioDevice) -> String {
        switch device.transport {
        case .bluetooth: "headphones"
        case .virtual, .aggregate: "waveform"
        case .hdmi, .displayPort, .thunderbolt: "display"
        default: "mic.fill"
        }
    }
}
