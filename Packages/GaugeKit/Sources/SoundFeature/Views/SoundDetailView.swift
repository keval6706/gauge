import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The Sound dropdown: the output in use and its volume, then the outputs to switch to.
struct SoundDetailView: View {
    enum TileKind: String, Equatable {
        case volume, outputs, mixer, input, apps
    }

    let model: SoundModel
    let microphone: MicrophoneModel
    let appAudio: AppAudioModel
    let customization: DropdownCustomization?

    @Environment(\.isDropdownSummary) private var isSummary

    private var palette: DropdownPalette { customization?.palette ?? DropdownPalette() }

    var body: some View {
        DropdownContainer {
            DropdownHeader(
                title: SoundMonitor.displayName, context: model.current?.name, value: headerValue, unit: nil,
                isLoading: !model.hasRead)
        } content: {
            ForEach(
                DropdownSummary.tiles(
                    Self.visibleTiles(
                        hasApps: !(customization?.apps.isEmpty ?? true),
                        order: customization?.visibleSectionIDs ?? SoundDropdown.sections.map(\.id)),
                    isSummary: isSummary),
                id: \.self
            ) { tile in
                switch tile {
                case .volume: SoundVolumeTile(model: model)
                case .outputs: SoundOutputsTile(model: model)
                case .mixer: SoundAppsTile(appAudio: appAudio, outputs: model.outputs)
                case .input: SoundMicrophoneTile(microphone: microphone)
                case .apps: DropdownAppsTile(bundleIDs: customization?.apps ?? [])
                }
            }
        }
        .environment(\.dropdownPalette, palette)
    }

    private var headerValue: String? {
        if model.isMuted { return String(localized: "Muted", bundle: .module) }
        return model.volume.map { Formatters.percent(Double($0)) }
    }

    /// The tiles in `order`, leaving out the apps row when it has no apps.
    static func visibleTiles(hasApps: Bool, order: [String]) -> [TileKind] {
        order.compactMap(TileKind.init(rawValue:)).filter { $0 != .apps || hasApps }
    }
}

/// The volume slider with a mute button, or why the volume can't be set here.
struct SoundVolumeTile: View {
    let model: SoundModel
    /// The slider's value while it is dragged, so the thumb doesn't jump back between reads.
    @State private var dragged: Double?

    var body: some View {
        Tile(title: LocalizedStringResource("Volume", bundle: .soundFeature)) {
            if model.canSetVolume {
                HStack(spacing: 8) {
                    Button {
                        model.toggleMute()
                    } label: {
                        Image(systemName: SoundRules.speakerSymbol(volume: model.volume, isMuted: model.isMuted))
                            .frame(width: 20)
                    }
                    .buttonStyle(.borderless)
                    .disabled(!model.canMute)
                    .help(Text(model.isMuted ? "Unmute" : "Mute", bundle: .module))
                    .accessibilityLabel(Text(model.isMuted ? "Unmute" : "Mute", bundle: .module))
                    Slider(value: sliderValue, in: 0...1) { editing in
                        if !editing { dragged = nil }
                    }
                    .accessibilityLabel(Text("Volume", bundle: .module))
                    Text(verbatim: Formatters.percent(dragged ?? Double(model.volume ?? 0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 40, alignment: .trailing)
                }
            } else {
                Text(
                    model.current == nil
                        ? "No output device." : "This device's volume is set on the device itself.",
                    bundle: .module
                )
                .foregroundStyle(.secondary)
            }
        }
    }

    private var sliderValue: Binding<Double> {
        Binding(
            get: { dragged ?? Double(model.volume ?? 0) },
            set: { value in
                dragged = value
                model.setVolume(Float(value))
            })
    }
}

/// The outputs, with a check on the one in use; click one to play through it.
struct SoundOutputsTile: View {
    let model: SoundModel

    var body: some View {
        Tile(title: LocalizedStringResource("Output Device", bundle: .soundFeature)) {
            if model.outputs.isEmpty {
                Text("No output devices.", bundle: .module).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.outputs) { device in
                        row(device)
                    }
                }
            }
        }
    }

    private func row(_ device: AudioDevice) -> some View {
        let isCurrent = device.uid == model.current?.uid
        let isHeadphones = isCurrent && model.isCurrentHeadphones
        return Button {
            model.select(device)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: SoundRules.deviceSymbol(device, isHeadphones: isHeadphones))
                    .frame(width: 18)
                    .foregroundStyle(.secondary)
                Text(verbatim: device.name)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(.rect)
            .padding(.vertical, 3)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? [.isSelected] : [])
    }
}
