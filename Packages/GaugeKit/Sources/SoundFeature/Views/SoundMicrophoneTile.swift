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
                if !microphone.unmutableInputs.isEmpty && microphone.isMicMuted { warning }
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

    private var warning: some View {
        let names = microphone.unmutableInputs.formatted(.list(type: .and))
        return Label {
            Text("Can't mute \(names): it has no mute or level control.", bundle: .module)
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
