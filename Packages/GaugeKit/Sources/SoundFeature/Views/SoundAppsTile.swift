import AppKit
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The mixer: a list of the apps using audio, each with its level; click one for its own page
/// with the volume (to 200%), mute, pin and the output it plays through.
struct SoundAppsTile: View {
    let appAudio: AppAudioModel
    /// The outputs an app can be sent to.
    let outputs: [AudioDevice]
    /// The app whose page is open; nil shows the list.
    @State private var openID: String?

    static let privacySettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")
        ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")

    private var openApp: AppAudioModel.App? {
        openID.flatMap { id in appAudio.apps.first { $0.id == id } }
    }

    var body: some View {
        Tile(
            title: openApp == nil ? LocalizedStringResource("App Volume", bundle: .soundFeature) : nil,
            qualifier: qualifier
        ) {
            if !appAudio.isSupported {
                Text("Per-app volume needs macOS 14.2 or later.", bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let app = openApp {
                SoundAppPage(app: app, appAudio: appAudio, outputs: outputs) { openID = nil }
            } else if appAudio.apps.isEmpty {
                Text("No apps are playing audio.", bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(appAudio.apps) { app in
                        if app.managesOwnAudio {
                            SoundOwnAudioRow(app: app)
                        } else {
                            SoundAppListRow(app: app, outputs: outputs) { openID = app.id }
                        }
                    }
                }
                if !appAudio.failedApps.isEmpty { failureNote }
            }
        }
    }

    private var qualifier: String? {
        guard openApp == nil else { return nil }
        let playing = appAudio.apps.filter(\.isPlaying).count
        return playing > 0 ? String(localized: "\(playing) playing", bundle: .module) : nil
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
        .padding(.top, 6)
    }
}

/// One app in the list: icon, name (and its output when not the default), a level bar, the
/// percent and a chevron. Click it to open the app's page.
struct SoundAppListRow: View {
    let app: AppAudioModel.App
    let outputs: [AudioDevice]
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                SoundAppIcon(app: app, size: 24)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(verbatim: app.name)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        if let output = SoundAppText.customOutput(app, outputs: outputs) {
                            Text(verbatim: "· \(output)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    if app.isControllable {
                        SoundLevelBar(volume: app.setting.volume, isMuted: app.setting.isMuted)
                    } else {
                        Text("Volume control is off to prevent echo.", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                if app.isControllable {
                    SoundAppText.percent(app.setting)
                        .frame(width: 44, alignment: .trailing)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.primary.opacity(isHovering ? 0.07 : 0))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6)
        .background { HoverTracker { hovering, _ in isHovering = hovering } }
        .accessibilityLabel(Text(verbatim: "\(app.name), \(SoundAppText.spokenVolume(app.setting))"))
        .accessibilityHint(Text("Opens its volume and output", bundle: .module))
    }
}

/// An app Gauge leaves alone because it runs its own audio engine (a pro-audio host, Zoom):
/// its icon and name, and a note instead of a level.
struct SoundOwnAudioRow: View {
    let app: AppAudioModel.App

    var body: some View {
        HStack(spacing: 9) {
            SoundAppIcon(app: app, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: app.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text("This app manages its own audio.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// One app's page: back to the list, the app and its volume, a large slider to 200%, Mute and
/// Pin, the outputs it can play through, and Reset.
struct SoundAppPage: View {
    let app: AppAudioModel.App
    let appAudio: AppAudioModel
    let outputs: [AudioDevice]
    let onBack: () -> Void
    @State private var dragged: Double?

    private var volume: Double { dragged ?? app.setting.volume }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onBack) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left").font(.system(size: 9, weight: .semibold))
                    Text("App Volume", bundle: .module)
                }
                .font(.callout)
                .foregroundStyle(Color.accentColor)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 10)
            header
                .padding(.bottom, 12)
            if app.kind == .callApp { callAppSection }
            if app.isControllable {
                controls
            } else {
                pinButton
            }
        }
    }

    /// The slider, Mute and Pin, the outputs and Reset.
    @ViewBuilder private var controls: some View {
        SoundSlider(
            value: volumeBinding, range: 0...AppAudioRules.maximumVolume, mark: 1, isDimmed: app.setting.isMuted,
            label: Text("\(app.name) volume", bundle: .module),
            onEditingChanged: { editing in if !editing { dragged = nil } })
        HStack {
            Text(verbatim: AppAudioRules.percentText(0))
            Spacer()
            Text(verbatim: AppAudioRules.percentText(1))
            Spacer()
            Text(verbatim: AppAudioRules.percentText(AppAudioRules.maximumVolume))
        }
        .font(.system(size: 10))
        .foregroundStyle(.tertiary)
        .padding(.top, 5)
        .padding(.bottom, 12)
        HStack(spacing: 6) {
            SoundToggleButton(
                title: Text(app.setting.isMuted ? "Unmute" : "Mute", bundle: .module), isOn: app.setting.isMuted,
                onColor: .red
            ) { appAudio.toggleMute(app: app.id) }
            SoundToggleButton(
                title: Text(app.isPinned ? "Pinned" : "Pin to Top", bundle: .module), isOn: app.isPinned,
                onColor: .accentColor
            ) { appAudio.togglePin(app: app.id) }
        }
        .padding(.bottom, 14)
        Text("Play Through", bundle: .module)
            .font(.caption.smallCaps().weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 4)
        VStack(alignment: .leading, spacing: 1) {
            SoundDeviceRow(
                name: String(localized: "Default Output", bundle: .module), kind: nil,
                symbol: "speaker.wave.2.fill", isSelected: app.setting.outputUID == nil
            ) { appAudio.setOutput(nil, app: app.id) }
            ForEach(outputs) { device in
                SoundDeviceRow(
                    device: device, symbol: SoundRules.deviceSymbol(device, isHeadphones: false),
                    isSelected: app.setting.outputUID == device.uid
                ) { appAudio.setOutput(device.uid, app: app.id) }
            }
        }
        Button {
            appAudio.reset(app: app.id)
        } label: {
            Text("Reset to 100% and Default Output", bundle: .module)
        }
        .buttonStyle(.link)
        .font(.callout)
        .disabled(app.setting == .standard)
        .padding(.top, 10)
    }

    private var pinButton: some View {
        SoundToggleButton(
            title: Text(app.isPinned ? "Pinned" : "Pin to Top", bundle: .module), isOn: app.isPinned,
            onColor: .accentColor
        ) { appAudio.togglePin(app: app.id) }
    }

    /// For a call app: why its volume control is off, or a reminder while it is on, and the
    /// switch.
    private var callAppSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                app.allowsControl
                    ? "Turn this off before sharing audio in a call, or others may hear an echo."
                    : "Volume control is off so that people on a call don't hear an echo when you share audio.",
                bundle: .module
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            let allowed = Binding(
                get: { app.allowsControl }, set: { _ in appAudio.toggleCallAppControl(app: app.id) })
            Toggle(isOn: allowed) {
                Text("Allow Volume Control", bundle: .module)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.bottom, 14)
    }

    private var header: some View {
        HStack(spacing: 10) {
            SoundAppIcon(app: app, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: app.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(
                verbatim: app.setting.isMuted
                    ? String(localized: "Muted", bundle: .module) : AppAudioRules.percentText(volume)
            )
            .font(.system(size: 22, weight: .light))
            .monospacedDigit()
            .foregroundStyle(SoundAppText.color(volume: volume, isMuted: app.setting.isMuted, plain: .primary))
        }
    }

    private var status: LocalizedStringResource {
        if app.setting.isMuted { return LocalizedStringResource("Muted", bundle: .soundFeature) }
        return app.isPlaying
            ? LocalizedStringResource("Playing", bundle: .soundFeature)
            : LocalizedStringResource("Not playing", bundle: .soundFeature)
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
