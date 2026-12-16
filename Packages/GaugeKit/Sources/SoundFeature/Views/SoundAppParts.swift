import AppKit
import SwiftUI
import SystemKit

/// A pill-shaped toggle filled with `onColor` while on.
struct SoundToggleButton: View {
    let title: Text
    let isOn: Bool
    let onColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(.callout)
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(
                    isOn ? AnyShapeStyle(onColor) : AnyShapeStyle(.primary.opacity(0.1)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// A thin bar showing an app's level: blue to 100%, orange past it, grey when muted.
struct SoundLevelBar: View {
    let volume: Double
    let isMuted: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let share = min(max(volume / AppAudioRules.maximumVolume, 0), 1)
            let half = width / 2
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.13))
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(isMuted ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.accentColor))
                        .frame(width: min(width * share, half))
                    if !isMuted, width * share > half {
                        Rectangle().fill(Color.orange).frame(width: width * share - half)
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// An app's icon, greyed while muted, with a green dot while it plays.
struct SoundAppIcon: View {
    let app: AppAudioModel.App
    let size: CGFloat

    var body: some View {
        Group {
            if let url = app.bundleURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .saturation(app.setting.isMuted ? 0 : 1)
        .opacity(app.setting.isMuted ? 0.5 : 1)
        .overlay(alignment: .bottomTrailing) {
            if app.isPlaying && !app.setting.isMuted {
                Circle()
                    .fill(.green)
                    .frame(width: size / 3.2, height: size / 3.2)
                    .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                    .offset(x: 2, y: 2)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Words and colours shared by the list and the page.
enum SoundAppText {
    /// The output's name when the app isn't on the default output.
    static func customOutput(_ app: AppAudioModel.App, outputs: [AudioDevice]) -> String? {
        guard let uid = app.setting.outputUID else { return nil }
        return outputs.first { $0.uid == uid }?.name
    }

    /// The percent, orange and bold when boosted, red "Muted" when muted.
    static func percent(_ setting: AppAudioSetting) -> some View {
        Text(
            verbatim: setting.isMuted
                ? String(localized: "Muted", bundle: .module) : AppAudioRules.percentText(setting.volume)
        )
        .font(.callout)
        .fontWeight(AppAudioRules.isBoosted(setting.volume) && !setting.isMuted ? .semibold : .regular)
        .monospacedDigit()
        .foregroundStyle(color(volume: setting.volume, isMuted: setting.isMuted, plain: .secondary))
    }

    /// Red when muted, orange when boosted, else `plain`.
    static func color(volume: Double, isMuted: Bool, plain: HierarchicalShapeStyle) -> AnyShapeStyle {
        if isMuted { return AnyShapeStyle(Color.red) }
        if AppAudioRules.isBoosted(volume) { return AnyShapeStyle(Color.orange) }
        return AnyShapeStyle(plain)
    }

    /// The volume as VoiceOver reads it.
    static func spokenVolume(_ setting: AppAudioSetting) -> String {
        setting.isMuted ? String(localized: "muted", bundle: .module) : AppAudioRules.percentText(setting.volume)
    }
}
