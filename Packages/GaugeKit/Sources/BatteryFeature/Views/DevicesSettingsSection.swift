import GaugeCore
import GaugeUI
import SwiftUI

/// The Devices part of the Battery page: every connected Bluetooth device, and every
/// chosen one, with a switch that shows it in the menu bar, then the red warning every
/// device shares.
struct DevicesSettingsSection: View {
    let devices: DeviceBatteryModel
    let settings: SettingsStore

    var body: some View {
        Section {
            let rows = DeviceSettingsRows.rows(devices: devices, settings: settings)
            if rows.isEmpty {
                Text(
                    LocalizedStringResource(
                        "Connected Bluetooth devices that report a battery appear here.", bundle: .batteryFeature)
                )
                .foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                DeviceSwitchRow(row: row, isOn: chosenBinding(row.id))
            }
            DeviceWarningRow(devices: devices, settings: settings)
        } header: {
            Text(LocalizedStringResource("Devices", bundle: .batteryFeature))
        } footer: {
            Text(LocalizedStringResource("Turn a device on to show it in the menu bar.", bundle: .batteryFeature))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        // Devices are read while the page is open: levels every 2 s, the Bluetooth report
        // when the page opens and then at most every 30 s.
        .task {
            var forceReport = true
            while !Task.isCancelled {
                await devices.refresh(forceReport: forceReport)
                forceReport = false
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func chosenBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { devices.isChosen(id) }, set: { devices.setChosen($0, id) })
    }
}

/// One device of the Devices list.
struct DeviceRowContent: Identifiable, Equatable {
    let id: String
    let name: String
    let symbolName: String
    /// The level, or nil while the device is not connected.
    let level: Double?
}

/// Which devices the Devices list shows.
@MainActor
enum DeviceSettingsRows {
    /// Every connected device and every chosen one (named from what was remembered while
    /// it is away), sorted by name so a row never moves when its switch changes.
    static func rows(devices: DeviceBatteryModel, settings: SettingsStore) -> [DeviceRowContent] {
        var rows: [String: DeviceRowContent] = [:]
        let known = settings.knownDevices
        for id in devices.chosenIDs {
            guard let device = known[id] else { continue }
            rows[id] = content(id: id, name: device.name, kind: DeviceKind(rawValue: device.kind) ?? .other, level: nil)
        }
        for device in devices.connected {
            rows[device.id] = content(id: device.id, name: device.name, kind: device.kind, level: device.level)
        }
        return rows.values.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    private static func content(id: String, name: String, kind: DeviceKind, level: Double?) -> DeviceRowContent {
        DeviceRowContent(
            id: id, name: name, symbolName: DeviceMenuBarItems.symbolName(kind: kind, name: name), level: level)
    }
}

/// A device's icon and name, its level or "Not Connected", and its switch.
private struct DeviceSwitchRow: View {
    let row: DeviceRowContent
    let isOn: Binding<Bool>

    var body: some View {
        let isConnected = row.level != nil
        Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                SidebarIcon(symbolName: row.symbolName, tint: .blue)
                    .saturation(isConnected ? 1 : 0)
                    .opacity(isConnected ? 1 : 0.6)
                Text(verbatim: row.name)
                    .lineLimit(1)
                    .foregroundStyle(isConnected ? .primary : .secondary)
                Spacer()
                if let level = row.level {
                    Text(verbatim: Formatters.percent(level)).monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Text(LocalizedStringResource("Not Connected", bundle: .batteryFeature)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// "Highlight in red below" for every device, with its switch and threshold slider.
private struct DeviceWarningRow: View {
    let devices: DeviceBatteryModel
    let settings: SettingsStore

    @State private var isOn = false
    @State private var threshold = DeviceMenuBarItems.warningRule.defaultThreshold

    private static let id = DeviceMenuBarItems.warningSettingsID
    private static let rule = DeviceMenuBarItems.warningRule

    var body: some View {
        let title = Text(LocalizedStringResource("Highlight in red below", bundle: .batteryFeature))
        let value = Formatters.percent(threshold)
        LabeledContent {
            HStack(spacing: 10) {
                Slider(
                    value: $threshold, in: Self.rule.range, step: Self.rule.step, label: { title },
                    onEditingChanged: thresholdEditingChanged
                )
                .labelsHidden()
                .accessibilityValue(Text(verbatim: value))
                Text(verbatim: value)
                    .monospacedDigit()
                    .frame(minWidth: 44, alignment: .trailing)
                    .accessibilityHidden(true)
            }
            .disabled(!isOn)
        } label: {
            HStack(spacing: 10) {
                Toggle(isOn: $isOn) { title }
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .fixedSize()
                title.accessibilityHidden(true)
            }
        }
        .onAppear {
            isOn = settings.warningEnabled(itemID: Self.id, default: Self.rule.defaultEnabled)
            threshold = settings.warningThreshold(itemID: Self.id, rule: Self.rule)
        }
        .onChange(of: isOn) { _, newValue in
            guard newValue != settings.warningEnabled(itemID: Self.id, default: Self.rule.defaultEnabled) else {
                return
            }
            settings.setWarningEnabled(newValue, itemID: Self.id)
            devices.settingsDidChange()
        }
    }

    /// Saves the threshold and redraws the menu bar when the slider is let go.
    private func thresholdEditingChanged(_ isEditing: Bool) {
        guard !isEditing else { return }
        settings.setWarningThreshold(threshold, itemID: Self.id)
        devices.settingsDidChange()
    }
}
