import GaugeCore
import GaugeUI
import SwiftUI

/// The Sound page's rows: lowering the volume when headphones disconnect.
struct SoundSettingsView: View {
    @Bindable var preferences: SoundPreferences

    var body: some View {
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
