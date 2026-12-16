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
                VStack(alignment: .leading, spacing: 12) {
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

/// One app in the mixer.
struct SoundAppRow: View {
    let app: AppAudioModel.App
    let appAudio: AppAudioModel
    let outputs: [AudioDevice]
    @State private var dragged: Double?

    private var volume: Double { dragged ?? app.setting.volume }
    private var isBoosted: Bool { AppAudioRules.isBoosted(volume) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                AppIcon(url: app.bundleURL, isPlaying: app.isPlaying)
                Text(verbatim: app.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if app.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text("Pinned", bundle: .module))
                }
                Spacer(minLength: 4)
                outputMenu
                moreMenu
            }
            HStack(spacing: 6) {
                Slider(value: volumeBinding, in: 0...AppAudioRules.maximumVolume) { editing in
                    if !editing { dragged = nil }
                }
                .controlSize(.small)
                .tint(isBoosted ? .orange : .accentColor)
                .disabled(app.setting.isMuted)
                .accessibilityLabel(Text("\(app.name) volume", bundle: .module))
                percent
                Button {
                    appAudio.setVolume(1, app: app.id)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(isBoosted ? Color.orange : Color.secondary)
                .opacity(abs(volume - 1) > 0.005 ? 1 : 0)
                .disabled(abs(volume - 1) <= 0.005)
                .help(Text("Back to 100%", bundle: .module))
                .accessibilityLabel(Text("Back to 100%", bundle: .module))
                Button {
                    appAudio.toggleMute(app: app.id)
                } label: {
                    Image(systemName: app.setting.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 18)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(app.setting.isMuted ? Color.red : Color.secondary)
                .help(Text(app.setting.isMuted ? "Unmute" : "Mute", bundle: .module))
                .accessibilityLabel(
                    Text(app.setting.isMuted ? "Unmute \(app.name)" : "Mute \(app.name)", bundle: .module))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var percent: some View {
        HStack(spacing: 1) {
            if isBoosted { Image(systemName: "bolt.fill").font(.caption2) }
            Text(verbatim: AppAudioRules.percentText(volume))
                .monospacedDigit()
        }
        .foregroundStyle(isBoosted ? Color.orange : Color.secondary)
        .frame(minWidth: 48, alignment: .trailing)
    }

    private var outputMenu: some View {
        Menu {
            Button {
                appAudio.setOutput(nil, app: app.id)
            } label: {
                if app.setting.outputUID == nil { Image(systemName: "checkmark") }
                Text("Default Output", bundle: .module)
            }
            Divider()
            ForEach(outputs) { device in
                Button {
                    appAudio.setOutput(device.uid, app: app.id)
                } label: {
                    if app.setting.outputUID == device.uid { Image(systemName: "checkmark") }
                    Text(verbatim: device.name)
                }
            }
        } label: {
            Text(verbatim: outputName)
                .lineLimit(1)
        }
        .menuStyle(.button)
        .controlSize(.small)
        .fixedSize()
        .frame(maxWidth: 120)
        .accessibilityLabel(Text("\(app.name) output", bundle: .module))
    }

    private var outputName: String {
        guard let uid = app.setting.outputUID else { return String(localized: "Default", bundle: .module) }
        return outputs.first { $0.uid == uid }?.name ?? String(localized: "Default", bundle: .module)
    }

    private var moreMenu: some View {
        Menu {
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
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text("More for \(app.name)", bundle: .module))
    }

    private var volumeBinding: Binding<Double> {
        Binding(
            get: { volume },
            set: { value in
                // Snap to 100% near it, so it's easy to land exactly there.
                let snapped = abs(value - 1) < 0.03 ? 1 : value
                dragged = snapped
                appAudio.setVolume(snapped, app: app.id)
            })
    }
}

/// An app's icon, with a green dot while it is playing.
private struct AppIcon: View {
    let url: URL?
    let isPlaying: Bool

    var body: some View {
        Group {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
                    .resizable()
            } else {
                Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: 22, height: 22)
        .overlay(alignment: .bottomTrailing) {
            if isPlaying {
                Circle()
                    .fill(.green)
                    .frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(.background, lineWidth: 1))
                    .accessibilityLabel(Text("Playing", bundle: .module))
            }
        }
    }
}
