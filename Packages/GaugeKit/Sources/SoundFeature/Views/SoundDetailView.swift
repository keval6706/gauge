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

/// The output's volume as a Control Center slider; click the speaker to mute.
struct SoundVolumeTile: View {
    let model: SoundModel
    /// The slider's value while it is dragged, so the knob doesn't jump back between reads.
    @State private var dragged: Double?

    var body: some View {
        Tile(
            title: LocalizedStringResource("Volume", bundle: .soundFeature),
            qualifier: model.isMuted ? String(localized: "Muted", bundle: .module) : nil
        ) {
            if model.canSetVolume {
                SoundSlider(
                    value: volume, symbol: SoundRules.speakerSymbol(volume: model.volume, isMuted: model.isMuted),
                    isDimmed: model.isMuted, label: Text("Volume", bundle: .module),
                    onSymbolTap: model.canMute ? { model.toggleMute() } : nil,
                    onEditingChanged: { editing in if !editing { dragged = nil } })
            } else {
                Text(
                    model.current == nil ? "No output device." : "This device's volume is set on the device itself.",
                    bundle: .module
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var volume: Binding<Double> {
        Binding(
            get: { dragged ?? Double(model.volume ?? 0) },
            set: { value in
                dragged = value
                model.setVolume(Float(value))
            })
    }
}

/// The outputs; the one in use is filled. Click one to play through it.
struct SoundOutputsTile: View {
    let model: SoundModel

    var body: some View {
        Tile(title: LocalizedStringResource("Output", bundle: .soundFeature)) {
            if model.outputs.isEmpty {
                Text("No output devices.", bundle: .module).font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(model.outputs) { device in
                        let isCurrent = device.uid == model.current?.uid
                        SoundDeviceRow(
                            device: device,
                            symbol: SoundRules.deviceSymbol(
                                device, isHeadphones: isCurrent && model.isCurrentHeadphones),
                            isSelected: isCurrent
                        ) { model.select(device) }
                    }
                }
            }
        }
    }
}
