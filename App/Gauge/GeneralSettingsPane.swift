import GaugeCore
import GaugeUI
import OSLog
import ServiceManagement
import SwiftUI

/// App-wide settings: launch at login, sampling interval, temperature unit and updates.
struct GeneralSettingsPane: View {
    @Bindable var model: SettingsModel

    @State private var loginItemStatus = SMAppService.mainApp.status
    @State private var launchAtLoginError: String?

    private static let logger = Log.logger(category: "app")

    var body: some View {
        Form {
            Section {
                SettingsPageHeader(appearance: .general)
            }
            Section {
                Toggle("Launch at login", isOn: launchAtLoginBinding)
                launchAtLoginNote
            }
            Section {
                SettingsPicker("Update interval", selection: $model.intervalSeconds) {
                    ForEach(SettingsModel.intervalChoices, id: \.self) { seconds in
                        Text(Duration.seconds(seconds), format: .units(width: .wide))
                            .tag(seconds)
                    }
                }
                SettingsPicker("Temperature unit", selection: $model.temperatureUnit) {
                    Text("Celsius (°C)").tag(TemperatureUnit.celsius)
                    Text("Fahrenheit (°F)").tag(TemperatureUnit.fahrenheit)
                }
            }
            UpdatesSettingsSection()
        }
        .formStyle(.grouped)
        // The user may have changed Login Items in System Settings while we were away.
        .onAppear { loginItemStatus = SMAppService.mainApp.status }
    }

    @ViewBuilder private var launchAtLoginNote: some View {
        if let launchAtLoginError {
            Label(launchAtLoginError, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.secondary)
                .font(.callout)
        } else if loginItemStatus == .requiresApproval {
            LabeledContent {
                Button("Open Login Items…") {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } label: {
                Text("Approve Gauge in System Settings → General → Login Items.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }
        }
    }

    /// On once registered, including while macOS waits for the user's approval.
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { loginItemStatus == .enabled || loginItemStatus == .requiresApproval },
            set: setLaunchAtLogin)
    }

    private func setLaunchAtLogin(_ isOn: Bool) {
        do {
            if isOn {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            Self.logger.error(
                "Launch at login change failed: \(error.localizedDescription, privacy: .public)")
            launchAtLoginError = error.localizedDescription
        }
        loginItemStatus = SMAppService.mainApp.status
    }
}
