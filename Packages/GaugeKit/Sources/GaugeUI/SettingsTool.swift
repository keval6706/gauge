import SwiftUI

/// A tool of Gauge's that isn't a menu bar item, such as the App Switcher: it can be turned on
/// and off and has a Settings page of its own.
@MainActor
public protocol SettingsTool: AnyObject {
    /// Whether the tool is on.
    var isEnabled: Bool { get set }
    /// The rows of its Settings page, in grouped `Section`s, without a `Form`.
    var settingsView: AnyView { get }
    /// Starts or stops the tool to match its settings. Call once launch has finished.
    func apply()
}
