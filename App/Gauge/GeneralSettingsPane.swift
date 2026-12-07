import GaugeCore
import OSLog
import ServiceManagement
import SwiftUI

/// App-wide settings: sampling interval, temperature unit and launch at login.
struct GeneralSettingsPane: View {
    @Bindable var model: SettingsModel

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?

    private static let logger = Log.logger(category: "app")

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: launchAtLoginBinding)
                if let launchAtLoginError {
                    Label(launchAtLoginError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }
            Section {
                Picker("Update interval", selection: $model.intervalSeconds) {
                    ForEach(SettingsModel.intervalChoices, id: \.self) { seconds in
                        Text(Duration.seconds(seconds), format: .units(width: .wide))
                            .tag(seconds)
                    }
                }
                Picker("Temperature unit", selection: $model.temperatureUnit) {
                    Text("Celsius").tag(TemperatureUnit.celsius)
                    Text("Fahrenheit").tag(TemperatureUnit.fahrenheit)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { launchAtLogin }, set: setLaunchAtLogin)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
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
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
