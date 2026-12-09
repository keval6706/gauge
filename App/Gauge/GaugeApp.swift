import SwiftUI

/// The Gauge menu bar app. It has no main window: status items are managed by
/// `StatusBarController` and the only scene is the standard Settings window. The Welcome
/// window is an AppKit window (`WelcomeWindowController`).
@main
struct GaugeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(model: appDelegate.settingsModel)
                .environment(appDelegate.updatesModel)
                .environment(appDelegate.welcome)
                .environment(appDelegate.dropdownHotkeys)
        }
        // The window is the size SettingsView gives it, like System Settings.
        .windowResizability(.contentSize)
    }
}
