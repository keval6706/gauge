import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The input in use, its level, and Mic Mute.
struct SoundMicrophoneTile: View {
    let microphone: MicrophoneModel
    @State private var dragged: Double?

    var body: some View {
        Tile(title: LocalizedStringResource("Microphone", bundle: .soundFeature)) {
            VStack(alignment: .leading, spacing: 8) {
                devicePicker
                HStack(spacing: 8) {
                    Button {
                        microphone.toggleMicMute()
                    } label: {
                        Image(systemName: microphone.isMicMuted ? "mic.slash.fill" : "mic.fill")
                            .foregroundStyle(microphone.isMicMuted ? Color.red : Color.primary)
                            .frame(width: 20)
                    }
                    .buttonStyle(.borderless)
                    .help(Text(microphone.isMicMuted ? "Turn Off Mic Mute" : "Mic Mute", bundle: .module))
                    .accessibilityLabel(Text(microphone.isMicMuted ? "Turn Off Mic Mute" : "Mic Mute", bundle: .module))
                    if microphone.canSetVolume {
                        Slider(value: levelBinding, in: 0...1) { editing in
                            if !editing { dragged = nil }
                        }
                        .disabled(microphone.isMicMuted)
                        .accessibilityLabel(Text("Input level", bundle: .module))
                        Text(verbatim: Formatters.percent(dragged ?? Double(microphone.volume ?? 0)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 40, alignment: .trailing)
                    } else {
                        Text("This input's level is set on the device itself.", bundle: .module)
                            .foregroundStyle(.secondary)
                    }
                }
                if microphone.isMicMuted && !microphone.unmutableInputs.isEmpty {
                    Label {
                        Text(
                            "Can't mute \(microphone.unmutableInputs.formatted(.list(type: .and))): it has no mute or level control.",
                            bundle: .module)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    }
                    .font(.callout)
                }
            }
        }
    }

    @ViewBuilder private var devicePicker: some View {
        if microphone.inputs.isEmpty {
            Text("No input devices.", bundle: .module).foregroundStyle(.secondary)
        } else {
            Picker(selection: deviceBinding) {
                ForEach(microphone.inputs) { device in
                    Text(verbatim: device.name).tag(Optional(device.uid))
                }
            } label: {
                Text("Input", bundle: .module)
            }
            .pickerStyle(.menu)
        }
    }

    private var deviceBinding: Binding<String?> {
        Binding(
            get: { microphone.current?.uid },
            set: { uid in
                if let device = microphone.inputs.first(where: { $0.uid == uid }) { microphone.select(device) }
            })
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
