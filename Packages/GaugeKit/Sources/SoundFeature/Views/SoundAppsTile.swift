import AppKit
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The mixer: one row per app with its volume (to 200%), mute, output and pin.
struct SoundAppsTile: View {
    let appAudio: AppAudioModel
    /// The outputs an app can be sent to.
    let outputs: [AudioDevice]

    static let privacySettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")
        ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")

    var body: some View {
        Tile(title: LocalizedStringResource("App Volume", bundle: .soundFeature)) {
            if !appAudio.isSupported {
                Text("Per-app volume needs macOS 14.2 or later.", bundle: .module)
                    .foregroundStyle(.secondary)
            } else if appAudio.apps.isEmpty {
                Text("No apps are playing audio.", bundle: .module)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(appAudio.apps) { app in
                        SoundAppRow(app: app, appAudio: appAudio, outputs: outputs)
                    }
                    if !appAudio.failedApps.isEmpty { failureNote }
                }
            }
        }
    }

    private var failureNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            let names = appAudio.failedApps.formatted(.list(type: .and))
            Label {
                Text("Couldn't change \(names). Allow Gauge under System Audio Recording.", bundle: .module)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            }
            .font(.callout)
            Button {
                NSWorkspace.shared.open(Self.privacySettingsURL)
            } label: {
                Text("Open Privacy & Security…", bundle: .module)
            }
            .buttonStyle(.link)
            .font(.callout)
        }
    }
}

/// One app in the mixer: its icon (click to mute), name and output, then its volume.
/// Right-click, or the "…" shown on hover, for mute, reset, pin and output.
struct SoundAppRow: View {
    let app: AppAudioModel.App
    let appAudio: AppAudioModel
    let outputs: [AudioDevice]
    /// Draws the row as hovered, for previews.
    var showsHover = false
    @State private var dragged: Double?
    @State private var isPointerOver = false

    private var isHovering: Bool { isPointerOver || showsHover }

    private var volume: Double { dragged ?? app.setting.volume }
    private var isBoosted: Bool { AppAudioRules.isBoosted(volume) && !app.setting.isMuted }

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            AppIconButton(app: app, isHovering: isHovering) { appAudio.toggleMute(app: app.id) }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: app.name)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                    if app.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityLabel(Text("Pinned", bundle: .module))
                    }
                    Spacer(minLength: 6)
                    if let output = customOutputName {
                        Label {
                            Text(verbatim: output).lineLimit(1).truncationMode(.middle)
                        } icon: {
                            Image(systemName: "speaker.wave.2.fill")
                        }
                        .labelStyle(OutputCaptionStyle())
                        .help(Text("Plays through \(output)", bundle: .module))
                    }
                    moreMenu
                        .opacity(isHovering ? 1 : 0)
                }
                HStack(spacing: 8) {
                    SoundSlider(
                        value: volumeBinding, range: 0...AppAudioRules.maximumVolume, style: .compact, mark: 1,
                        isDimmed: app.setting.isMuted, label: Text("\(app.name) volume", bundle: .module),
                        onEditingChanged: { editing in if !editing { dragged = nil } })
                    percent
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .background { HoverTracker { hovering, _ in isPointerOver = hovering } }
        .contextMenu { actions }
        .accessibilityElement(children: .contain)
    }

    private var percent: some View {
        HStack(spacing: 1) {
            if isBoosted { Image(systemName: "bolt.fill").font(.system(size: 8, weight: .bold)) }
            Text(
                verbatim: app.setting.isMuted
                    ? String(localized: "Muted", bundle: .module) : AppAudioRules.percentText(volume)
            )
            .monospacedDigit()
        }
        .font(.callout)
        .foregroundStyle(isBoosted ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
        .frame(width: 46, alignment: .trailing)
    }

    @ViewBuilder private var outputItems: some View {
        Picker(selection: outputBinding) {
            Text("Default Output", bundle: .module).tag(String?.none)
            Divider()
            ForEach(outputs) { device in
                Text(verbatim: device.name).tag(Optional(device.uid))
            }
        } label: {
            EmptyView()
        }
        .pickerStyle(.inline)
    }

    private var moreMenu: some View {
        Menu {
            actions
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 14)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text("More for \(app.name)", bundle: .module))
    }

    @ViewBuilder private var actions: some View {
        Button {
            appAudio.toggleMute(app: app.id)
        } label: {
            Text(app.setting.isMuted ? "Unmute" : "Mute", bundle: .module)
        }
        Button {
            appAudio.setVolume(1, app: app.id)
        } label: {
            Text("Volume to 100%", bundle: .module)
        }
        .disabled(abs(app.setting.volume - 1) < 0.005)
        Menu {
            outputItems
        } label: {
            Text("Output", bundle: .module)
        }
        Divider()
        Button {
            appAudio.togglePin(app: app.id)
        } label: {
            Text(app.isPinned ? "Unpin" : "Pin to Top", bundle: .module)
        }
        Button {
            appAudio.reset(app: app.id)
        } label: {
            Text("Reset Volume and Output", bundle: .module)
        }
        .disabled(app.setting == .standard)
    }

    /// The output's name when the app isn't on the default output.
    private var customOutputName: String? {
        guard let uid = app.setting.outputUID else { return nil }
        return outputs.first { $0.uid == uid }?.name
    }

    private var outputBinding: Binding<String?> {
        Binding(get: { app.setting.outputUID }, set: { appAudio.setOutput($0, app: app.id) })
    }

    private var volumeBinding: Binding<Double> {
        Binding(
            get: { volume },
            set: { value in
                // Snap to 100% near it, so it's easy to land exactly there.
                let snapped = abs(value - 1) < 0.04 ? 1 : value
                dragged = snapped
                appAudio.setVolume(snapped, app: app.id)
            })
    }
}

/// An app's icon: a green dot while it plays, a mute badge while muted, and a speaker over it on
/// hover, as clicking it mutes or unmutes.
private struct AppIconButton: View {
    let app: AppAudioModel.App
    let isHovering: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            icon
                .frame(width: 28, height: 28)
                .saturation(app.setting.isMuted ? 0 : 1)
                .opacity(app.setting.isMuted ? 0.55 : 1)
                .overlay {
                    if isHovering {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(.black.opacity(0.35))
                        Image(systemName: app.setting.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .overlay(alignment: .bottomTrailing) { badge }
        }
        .buttonStyle(.plain)
        .help(Text(app.setting.isMuted ? "Unmute" : "Mute", bundle: .module))
        .accessibilityLabel(Text(app.setting.isMuted ? "Unmute \(app.name)" : "Mute \(app.name)", bundle: .module))
    }

    @ViewBuilder private var icon: some View {
        if let url = app.bundleURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
                .resizable()
                .interpolation(.high)
        } else {
            Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var badge: some View {
        if app.setting.isMuted {
            Image(systemName: "speaker.slash.fill")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 13, height: 13)
                .background(Circle().fill(.red))
                .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                .offset(x: 3, y: 3)
        } else if app.isPlaying {
            Circle()
                .fill(.green)
                .frame(width: 8, height: 8)
                .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                .offset(x: 2, y: 2)
                .accessibilityLabel(Text("Playing", bundle: .module))
        }
    }
}

/// A small grey icon and name, for an app's chosen output.
private struct OutputCaptionStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 8, weight: .semibold))
            configuration.title
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: 120, alignment: .trailing)
    }
}
