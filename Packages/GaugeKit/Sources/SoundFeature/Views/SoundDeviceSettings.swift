import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// Settings rows for outputs: where alert sounds play, and which outputs Next Sound Output
/// moves between.
struct SoundOutputSettings: View {
    let model: SoundModel
    @Bindable var preferences: SoundPreferences

    var body: some View {
        Picker(selection: effectsBinding) {
            ForEach(model.outputs) { device in
                Text(verbatim: device.name).tag(Optional(device.uid))
            }
        } label: {
            Text("Play sound effects through", bundle: .module)
            Text("Alert sounds and interface sounds.", bundle: .module)
        }
        LabeledContent {
            EmptyView()
        } label: {
            Text("Next Sound Output moves between", bundle: .module)
            Text("With none ticked, it moves between every output.", bundle: .module)
        }
        ForEach(model.outputs) { device in
            Toggle(isOn: cycleBinding(device.uid)) {
                Text(verbatim: device.name)
            }
        }
    }

    private var effectsBinding: Binding<String?> {
        Binding(
            get: { model.soundEffectsDevice?.uid },
            set: { uid in
                if let device = model.outputs.first(where: { $0.uid == uid }) { model.selectSoundEffects(device) }
            })
    }

    private func cycleBinding(_ uid: String) -> Binding<Bool> {
        Binding(
            get: { preferences.cycleOutputs.contains(uid) },
            set: { isOn in
                preferences.cycleOutputs.removeAll { $0 == uid }
                if isOn { preferences.cycleOutputs.append(uid) }
            })
    }
}

/// A priority list's settings: the switch, and the devices in order, dragged to reorder.
struct SoundPrioritySettings: View {
    @Bindable var priority: DevicePriorityModel

    var body: some View {
        Toggle(isOn: $priority.isEnabled) {
            if priority.scope == .output {
                Text("Choose outputs by priority", bundle: .module)
                Text("When an output connects or disconnects, the first connected one below is used.", bundle: .module)
            } else {
                Text("Choose microphones by priority", bundle: .module)
                Text(
                    "When a microphone connects or disconnects, the first connected one below is used.",
                    bundle: .module)
            }
        }
        if priority.isEnabled, !priority.entries.isEmpty {
            DraggableRows(ids: priority.entries.map(\.uid), rowHeight: 30) { uid in
                if let index = priority.entries.firstIndex(where: { $0.uid == uid }) {
                    row(priority.entries[index], rank: index + 1)
                }
            }
            .onMoveRow { priority.move($0, to: $1) }
            .formListRows()
        }
    }

    private func row(_ entry: PriorityEntry, rank: Int) -> some View {
        let isConnected = priority.connected.contains(entry.uid)
        return HStack(spacing: 8) {
            Text(verbatim: "\(rank)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 18, alignment: .trailing)
            Text(verbatim: entry.name)
                .lineLimit(1)
                .foregroundStyle(isConnected ? .primary : .secondary)
            if entry.uid == priority.currentUID {
                Text("In Use", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
            }
            Spacer(minLength: 4)
            if !isConnected {
                Text("Not connected", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.orange)
                Button {
                    priority.remove(entry.uid)
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(Text("Forget this device", bundle: .module))
            }
            DragHandle()
        }
        .contextMenu {
            if !isConnected {
                Button {
                    priority.remove(entry.uid)
                } label: {
                    Text("Forget This Device", bundle: .module)
                }
            }
        }
    }
}
