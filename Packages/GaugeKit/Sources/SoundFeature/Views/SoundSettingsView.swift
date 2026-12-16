import GaugeCore
import GaugeUI
import SwiftUI

/// The Sound page's rows: lowering the volume when headphones disconnect, and which apps the
/// App Volume list shows.
struct SoundSettingsView: View {
    @Bindable var preferences: SoundPreferences
    @Bindable var appAudio: AppAudioModel

    var body: some View {
        headphones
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
            } label: {
                Text(verbatim: name)
            }
        }
    }

    private var hiddenApps: [(key: String, value: String)] {
        appAudio.hiddenApps.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
    }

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
