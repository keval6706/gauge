import GaugeCore
import GaugeUI
import SwiftUI

/// The Sound page's rows: lowering the volume when headphones disconnect, and which apps the
/// App Volume list shows.
struct SoundSettingsView: View {
    @Bindable var preferences: SoundPreferences
    @Bindable var appAudio: AppAudioModel
    let model: SoundModel
    @Bindable var microphone: MicrophoneModel
    let outputPriority: DevicePriorityModel
    let inputPriority: DevicePriorityModel

    var body: some View {
        headphones
        volumeKeys
        SoundOutputSettings(model: model, preferences: preferences)
        SoundPrioritySettings(priority: outputPriority)
        SoundPrioritySettings(priority: inputPriority)
        Toggle(isOn: $microphone.allowsCallAppsToUnmute) {
            Text("Let call apps turn off Mic Mute", bundle: .module)
            Text("Unmuting in a call app's own controls turns Mic Mute off everywhere.", bundle: .module)
        }
        if appAudio.isSupported { appList }
    }

    @ViewBuilder private var appList: some View {
        Toggle(isOn: $appAudio.hidesInactiveApps) {
            Text("Hide apps that aren't playing", bundle: .module)
            Text("Pinned apps and apps you changed stay listed.", bundle: .module)
        }
        LabeledContent {
            if appAudio.hiddenApps.isEmpty {
                Text("None", bundle: .module).foregroundStyle(.secondary)
            }
        } label: {
            Text("Hidden apps", bundle: .module)
            Text("Hidden apps play as usual. Right-click an app in App Volume to hide it.", bundle: .module)
        }
        ForEach(hiddenApps, id: \.key) { id, name in
            LabeledContent {
                Button {
                    appAudio.show(app: id)
                } label: {
                    Text("Show", bundle: .module)
                }
                .centeredInFormRow()
            } label: {
                Text(verbatim: name)
            }
        }
    }

    private var hiddenApps: [(key: String, value: String)] {
        appAudio.hiddenApps.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
    }

    @ViewBuilder private var volumeKeys: some View {
        Toggle(isOn: $preferences.finerVolumeSteps) {
            Text("Finer volume key steps", bundle: .module)
            Text("The volume keys move in quarter steps, as with Option-Shift held.", bundle: .module)
        }
        if preferences.finerVolumeSteps, preferences.volumeKeysNeedPermission {
            LabeledContent {
                Button {
                    NSWorkspace.shared.open(Self.accessibilitySettings)
                } label: {
                    Text("Open Accessibility Settings…", bundle: .module)
                }
            } label: {
                Label {
                    Text("Allow Gauge under Accessibility, then turn this off and on again.", bundle: .module)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                }
            }
        }
    }

    private static let accessibilitySettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    @ViewBuilder private var headphones: some View {
        Toggle(isOn: $preferences.lowersOnHeadphonesDisconnect) {
            Text("Lower volume when headphones disconnect", bundle: .module)
            Text("So the speakers don't play at the headphones' volume.", bundle: .module)
        }
        if preferences.lowersOnHeadphonesDisconnect {
            LabeledContent {
                HStack {
                    Slider(value: $preferences.disconnectVolume, in: 0...1, step: 0.05)
                        .frame(maxWidth: 180)
                        .accessibilityLabel(Text("Volume after disconnecting", bundle: .module))
                    Text(verbatim: Formatters.percent(preferences.disconnectVolume))
                        .monospacedDigit()
                        .frame(minWidth: 40, alignment: .trailing)
                }
            } label: {
                Text("Lower to", bundle: .module)
            }
        }
    }
}
