import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The input's level as a Control Center slider (click the microphone for Mic Mute), then the
/// inputs to record from.
struct SoundMicrophoneTile: View {
    let microphone: MicrophoneModel
    @State private var dragged: Double?

    var body: some View {
        Tile(
            title: LocalizedStringResource("Microphone", bundle: .soundFeature),
            qualifier: microphone.isMicMuted ? String(localized: "Mic Mute On", bundle: .module) : nil
        ) {
            VStack(alignment: .leading, spacing: 8) {
                level
                if let warning = microphone.warning { warningLabel(warning) }
                if !microphone.inputs.isEmpty {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(microphone.inputs) { device in
                            SoundDeviceRow(
                                device: device, symbol: SoundRules.inputSymbol(device),
                                isSelected: device.uid == microphone.current?.uid
                            ) { microphone.select(device) }
                        }
                    }
                } else {
                    Text("No input devices.", bundle: .module).font(.callout).foregroundStyle(.secondary)
                }
                preferredNote
            }
        }
    }

    @ViewBuilder private var level: some View {
        let symbol = microphone.isMicMuted ? "mic.slash.fill" : "mic.fill"
        let label = Text(microphone.isMicMuted ? "Turn Off Mic Mute" : "Mic Mute", bundle: .module)
        HStack(spacing: 8) {
            SoundRoundButton(symbol: symbol, isActive: microphone.isMicMuted, label: label) {
                microphone.toggleMicMute()
            }
            if microphone.canSetVolume {
                SoundSlider(
                    value: levelBinding, isDimmed: microphone.isMicMuted, label: Text("Input level", bundle: .module),
                    onEditingChanged: { editing in if !editing { dragged = nil } })
            } else {
                Text("This input's level is set on the device itself.", bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Which microphone Gauge keeps to, with a way back to following macOS.
    @ViewBuilder private var preferredNote: some View {
        if microphone.isPreferredMissing {
            note(Text("Using the default until your chosen microphone is back.", bundle: .module))
        } else if let name = microphone.preferredName {
            note(Text("Gauge switches back to \(name) whenever macOS changes the microphone.", bundle: .module))
        }
    }

    private func note(_ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            text
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                microphone.select(nil)
            } label: {
                Text("Follow macOS", bundle: .module)
            }
            .buttonStyle(.link)
            .font(.caption)
        }
    }

    private func warningLabel(_ warning: MicMuteWarning) -> some View {
        Label {
            switch warning {
            case .notMuted(let names):
                Text("Couldn't confirm \(names.formatted(.list(type: .and))) is muted.", bundle: .module)
            case .notRestored(let names):
                Text(
                    "Couldn't confirm \(names.formatted(.list(type: .and))) is back as it was. Check its level here.",
                    bundle: .module)
            case .unreadable:
                Text("Couldn't read the microphones to confirm they're muted.", bundle: .module)
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
        }
        .font(.callout)
    }

    private var levelBinding: Binding<Double> {
        Binding(
            get: { dragged ?? Double(microphone.volume ?? 0) },
            set: { value in
                dragged = value
                microphone.setVolume(Float(value))
            })
    }
}
