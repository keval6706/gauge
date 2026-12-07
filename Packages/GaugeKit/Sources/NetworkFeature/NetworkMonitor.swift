import AppKit
import GaugeCore
import GaugeUI
import SwiftUI
import os

/// Network download and upload rates across Wi-Fi and Ethernet, plus each adapter's
/// address and the totals for this session.
///
/// Everything is read locally (`getifaddrs`, SystemConfiguration, CoreWLAN): this feature
/// makes no network requests. A public address appears only if a
/// ``PublicAddressProviding`` is injected.
public final class NetworkMonitor: Feature {
    /// Stable identifier, `"network"`.
    public static let id: FeatureID = "network"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("Network", bundle: .networkFeature)
    /// SF Symbol shown in Settings, `"network"`.
    public static let symbolName = "network"

    /// System Settings' Network pane. A local URL scheme handled by the system, not a request.
    static let networkSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")!
    /// System Settings' bundle identifier, the fallback when the pane URL doesn't open.
    static let systemSettingsBundleID = "com.apple.systempreferences"

    /// The feature's observable state.
    let model: NetworkModel
    /// The dropdown's options, shared by the detail and settings views.
    let preferences: NetworkPreferences
    private let locationAccess: any LocationAccess
    private let publicAddress: any PublicAddressProviding
    private var subscription: SamplerSubscription?
    /// The Wi-Fi name option as last seen, so a change to it (not to another option) is noticed.
    private var showedWiFiName: Bool
    private let logger = Log.logger(category: "network")

    /// Creates the feature. Pass a custom `reader` only in tests or previews; pass your
    /// own `publicAddress` provider to show a public IP (v1 ships none).
    public convenience init(
        reader: any NetworkReading = SystemNetworkReader(),
        publicAddress: any PublicAddressProviding = NoPublicAddress()
    ) {
        self.init(
            reader: reader, preferences: NetworkPreferences(), locationAccess: SystemLocationAccess(),
            publicAddress: publicAddress)
    }

    /// Creates the feature with its options, Location access and public-address seam injected.
    init(
        reader: any NetworkReading, preferences: NetworkPreferences, locationAccess: any LocationAccess,
        publicAddress: any PublicAddressProviding
    ) {
        self.model = NetworkModel(reader: reader)
        self.preferences = preferences
        self.locationAccess = locationAccess
        self.publicAddress = publicAddress
        self.showedWiFiName = preferences.showWiFiName
        preferences.onChange = { [weak self] in
            self?.preferencesDidChange()
        }
    }

    /// Interface counters exist on every supported Mac.
    public var isAvailable: Bool { true }

    /// A single "Network" item showing ↓/↑ rates, available in every menu bar style.
    public var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: "network", title: Self.displayName, caption: Self.displayName,
            summary: LocalizedStringResource(
                "Download and upload rates across Wi-Fi and Ethernet.", bundle: .networkFeature),
            symbolName: Self.symbolName, tint: .blue, defaultEnabled: true,
            widestValueText: RateFormat.rate(Self.widestRate), warningRule: nil,
            formatThreshold: { RateFormat.rate($0) },
            reading: { [model] in Self.menuBarReading(model) })
        return [item]
    }

    /// The rate whose text is the widest the menu bar expects, "999.4 MB/s".
    private static let widestRate = 999_400_000.0

    /// The menu bar reading for `model`: ↓ download over ↑ upload, each as a fraction of
    /// the chart's peak. The single value, meter and graph use the larger direction
    /// (native-ui spec: a single value shows the larger rate). Never a warning.
    static func menuBarReading(_ model: NetworkModel) -> MenuBarReading {
        let usage = model.displayedUsage
        let peak = model.chartPeak
        let pair = MenuBarPair(
            top: half(symbol: "arrow.down", label: "Download", rate: usage?.download, peak: peak),
            bottom: half(symbol: "arrow.up", label: "Upload", rate: usage?.upload, peak: peak))
        let history = zip(model.downloadHistory.elements, model.uploadHistory.elements).map { max($0, $1) }
        return MenuBarReading(
            valueText: usage.map { RateFormat.rate(max($0.download, $0.upload)) },
            fraction: usage.map { max($0.download, $0.upload) / peak },
            history: history, historyRange: 0...peak, warningValue: nil, pair: pair)
    }

    private static func half(
        symbol: String, label: String.LocalizationValue, rate: Double?, peak: Double
    ) -> MenuBarPair.Half {
        MenuBarPair.Half(
            symbol: symbol, label: LocalizedStringResource(label, bundle: .networkFeature),
            valueText: rate.map { RateFormat.rate($0) }, fraction: rate.map { $0 / peak })
    }

    /// The popover detail view.
    public var detailView: AnyView {
        AnyView(NetworkDetailView(model: model, preferences: preferences))
    }

    /// The dropdown options: inactive adapters and the Wi-Fi name, with a note when Location is off.
    public var settingsView: AnyView? {
        AnyView(NetworkSettingsView(preferences: preferences, locationAccess: locationAccess))
    }

    /// "Open Network Settings…".
    public var menuItems: [DropdownMenuItem] {
        let openSettings = DropdownMenuItem(
            id: "networkSettings",
            title: LocalizedStringResource("Open Network Settings…", bundle: .networkFeature)
        ) { [logger] in
            Self.openNetworkSettings(logger: logger)
        }
        return [openSettings]
    }

    /// Samples on every tick of `sampler`, starting right away from a fresh baseline.
    /// Calling it again replaces the previous subscription.
    public func start(sampler: Sampler) {
        model.reset()
        subscription = sampler.subscribe { [weak model] in
            await model?.sample()
        }
        sampleNow()
    }

    /// Stops sampling.
    public func stop() {
        subscription?.cancel()
        subscription = nil
    }

    /// Reads Wi-Fi state while the detail view is visible, samples at once and asks the
    /// public-address seam (which, by default, answers `nil` without a request).
    public func detailDidOpen() {
        model.includeWiFi = true
        sampleNow()
        Task { [model, publicAddress] in await model.refreshPublicAddress(using: publicAddress) }
    }

    /// Stops reading Wi-Fi state, which is only shown in the detail view.
    public func detailDidClose() {
        model.includeWiFi = false
    }

    /// Asks for Location permission, the only path that does, when the user has just
    /// turned on the Wi-Fi name and the app isn't yet allowed to read it.
    private func preferencesDidChange() {
        let turnedOn = preferences.showWiFiName && !showedWiFiName
        showedWiFiName = preferences.showWiFiName
        guard turnedOn, !locationAccess.isAuthorized else { return }
        locationAccess.requestAccess()
    }

    /// Opens the Network pane, or System Settings itself when the pane URL is refused.
    private static func openNetworkSettings(logger: Logger) {
        let workspace = NSWorkspace.shared
        guard !workspace.open(networkSettingsURL) else { return }
        logger.error("Couldn't open the Network settings pane; opening System Settings")
        guard let app = workspace.urlForApplication(withBundleIdentifier: systemSettingsBundleID) else {
            logger.error("App not found: \(systemSettingsBundleID, privacy: .public)")
            return
        }
        workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error {
                logger.error("Couldn't open System Settings: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow() {
        Task { [model] in await model.sample() }
    }
}
