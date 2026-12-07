import Foundation
import GaugeCore
import GaugeUI
import SwiftUI

/// Placeholder for the Sensors feature until its task lands: it shows nothing and samples
/// nothing, so the registry compiles and the app shows only the features that are built.
public final class SensorsMonitor: Feature {
    /// Stable identifier, `"sensors"`.
    public static let id: FeatureID = "sensors"
    /// User-visible name.
    public static let displayName = LocalizedStringResource(
        "Sensors", bundle: .atURL(Bundle.module.bundleURL))
    /// SF Symbol shown in Settings.
    public static let symbolName = "thermometer.medium"

    /// Creates the placeholder feature.
    public init() {}

    /// Not available until the feature is built, so the app hides it.
    public var isAvailable: Bool { false }

    /// No menu bar items yet.
    public var menuBarItems: [MenuBarItem] { [] }

    /// An empty detail view.
    public var detailView: AnyView { AnyView(EmptyView()) }

    /// No dropdown options yet.
    public var settingsView: AnyView? { nil }

    /// Nothing to sample yet.
    public func start(sampler: Sampler) {}

    /// Nothing to stop.
    public func stop() {}

    /// Nothing to do when the detail view opens.
    public func detailDidOpen() {}

    /// Nothing to do when the detail view closes.
    public func detailDidClose() {}
}
