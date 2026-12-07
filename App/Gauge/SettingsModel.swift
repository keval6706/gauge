import GaugeCore
import GaugeUI
import Observation

/// Observable front for `SettingsStore` used by the Settings window. Every change
/// is persisted immediately and applied to the menu bar and sampler.
@MainActor
@Observable
final class SettingsModel {
    /// Sampling intervals offered in Settings, in seconds.
    static let intervalChoices = [1, 2, 5]

    /// Features that can run on this Mac, in menu bar order.
    let features: [any Feature]

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sampler: Sampler
    @ObservationIgnored private let controller: StatusBarController

    private var enabled: [String: Bool] = [:]
    private var styles: [String: MenuBarStyle] = [:]

    /// Sampling interval in whole seconds (one of `intervalChoices`).
    var intervalSeconds: Int {
        didSet {
            settings.interval = .seconds(intervalSeconds)
            sampler.interval = settings.interval
        }
    }

    /// Unit used to display temperatures.
    var temperatureUnit: TemperatureUnit {
        didSet { settings.temperatureUnit = temperatureUnit }
    }

    init(
        features: [any Feature], settings: SettingsStore, sampler: Sampler,
        controller: StatusBarController
    ) {
        self.features = features.filter(\.isAvailable)
        self.settings = settings
        self.sampler = sampler
        self.controller = controller
        self.intervalSeconds = Int(settings.interval.components.seconds)
        self.temperatureUnit = settings.temperatureUnit
        for item in self.features.flatMap(\.menuBarItems) {
            enabled[item.id] = settings.isEnabled(itemID: item.id, default: item.defaultEnabled)
            styles[item.id] = item.resolvedStyle(
                settings.style(itemID: item.id, default: item.supportedStyles[0]))
        }
    }

    /// Whether `item` is shown in the menu bar.
    func isEnabled(_ item: MenuBarItem) -> Bool {
        enabled[item.id] ?? item.defaultEnabled
    }

    /// Shows or hides `item` in the menu bar.
    func setEnabled(_ on: Bool, _ item: MenuBarItem) {
        setEnabled(on, items: [item])
    }

    /// Whether any of `feature`'s items is shown in the menu bar.
    func isEnabled(_ feature: any Feature) -> Bool {
        feature.menuBarItems.contains(where: isEnabled)
    }

    /// Shows or hides all of `feature`'s items.
    func setEnabled(_ on: Bool, _ feature: any Feature) {
        setEnabled(on, items: feature.menuBarItems)
    }

    /// The display style of `item`.
    func style(_ item: MenuBarItem) -> MenuBarStyle {
        styles[item.id] ?? item.supportedStyles[0]
    }

    /// Changes the display style of `item`.
    func setStyle(_ style: MenuBarStyle, _ item: MenuBarItem) {
        settings.setStyle(style, itemID: item.id)
        styles[item.id] = style
        controller.reload()
    }

    private func setEnabled(_ on: Bool, items: [MenuBarItem]) {
        for item in items {
            settings.setEnabled(on, itemID: item.id)
            enabled[item.id] = on
        }
        controller.reload()
    }
}
