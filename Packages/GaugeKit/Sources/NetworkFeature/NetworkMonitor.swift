import AppKit
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit
import os

/// Network download and upload rates across Wi-Fi and Ethernet, plus each adapter's
/// address and the totals for this session.
///
/// Everything is read locally (`getifaddrs`, SystemConfiguration, CoreWLAN). The one
/// exception is opt-in: with "Show public IP address" on, opening the dropdown asks
/// freeipapi.com for the public IPv4 and IPv6 addresses, and api64.ipify.org for the IPv6
/// address only when freeipapi.com can't answer (see ``PublicAddressModel``).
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
    /// The public-address lookups, made only while the dropdown is open and the option is on.
    let publicAddresses: PublicAddressModel
    /// The routing state and its changes, watched while the feature runs.
    let localNetwork: LocalNetworkModel
    /// Whether the dropdown is open.
    private var isDetailOpen = false
    /// The public address option as last seen.
    private var showedPublicAddress: Bool
    private var subscription: SamplerSubscription?
    /// Lets history take each sample once.
    private var historyFreshness = HistoryFreshness()
    /// The Wi-Fi name option as last seen, so a change to it (not to another option) is noticed.
    private var showedWiFiName: Bool
    private let logger = Log.logger(category: "network")

    /// Creates the feature. Pass a custom `reader` or `publicAddress` only in tests or previews.
    public convenience init(
        reader: any NetworkReading = SystemNetworkReader(),
        publicAddress: any PublicAddressProviding = FallbackPublicAddress.standard
    ) {
        self.init(
            reader: reader, preferences: NetworkPreferences(), locationAccess: SystemLocationAccess(),
            publicAddress: publicAddress)
    }

    /// Creates the feature with its options, Location access and public-address seam injected.
    init(
        reader: any NetworkReading, preferences: NetworkPreferences, locationAccess: any LocationAccess,
        publicAddress: any PublicAddressProviding,
        changeWatcher: any NetworkChangeWatching = NetworkChangeWatcher(),
        configurationReader: any NetworkConfigurationReading = SystemNetworkConfigurationReader()
    ) {
        self.model = NetworkModel(reader: reader)
        self.localNetwork = LocalNetworkModel(
            watcher: changeWatcher, reader: configurationReader, events: NetworkEvents())
        self.preferences = preferences
        self.locationAccess = locationAccess
        self.publicAddresses = PublicAddressModel(provider: publicAddress)
        self.showedWiFiName = preferences.showWiFiName
        self.showedPublicAddress = preferences.showPublicAddress
        preferences.onChange = { [weak self] in
            self?.preferencesDidChange()
        }
        model.onSnapshot = { [weak self] snapshot in
            self?.snapshotDidArrive(snapshot)
        }
        // Location is asked about only while the Wi-Fi name is on.
        localNetwork.isWiFiNameReadable = { [preferences, locationAccess] in
            preferences.showWiFiName && locationAccess.isAuthorized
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
            warningRule: nil,
            formatThreshold: { RateFormat.rate($0) },
            reading: { [model] in Self.menuBarReading(model) })
        return [item]
    }

    /// The menu bar reading for `model`: ↓ download over ↑ upload, each as a fraction of
    /// the chart's peak. The single value, meter and graph use the larger direction
    /// (native-ui spec: a single value shows the larger rate). Never a warning.
    static func menuBarReading(_ model: NetworkModel) -> MenuBarReading {
        let usage = model.displayedUsage
        let peak = model.chartPeak
        let pair = MenuBarPair(
            top: half(symbol: "arrow.down", label: "Download", rate: usage?.download, peak: peak),
            bottom: half(symbol: "arrow.up", label: "Upload", rate: usage?.upload, peak: peak),
            reservedValueTexts: RateFormat.steadyWidthTexts())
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
        AnyView(
            NetworkDetailView(
                model: model, preferences: preferences, publicAddresses: publicAddresses, localNetwork: localNetwork))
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

    /// The upload and download rates of a sample not reported yet; [] while stopped or stale.
    public func historyValues() -> [HistoryValue] {
        guard subscription != nil, model.status == .ok, let usage = model.usage,
            historyFreshness.isFresh(model.sampleStamp)
        else { return [] }
        return [
            HistoryValue(Self.uploadSeriesKey, usage.upload),
            HistoryValue(Self.downloadSeriesKey, usage.download),
        ]
    }

    /// The stored series of the upload rate, bytes per second.
    static let uploadSeriesKey = "network.upload"
    /// The stored series of the download rate, bytes per second.
    static let downloadSeriesKey = "network.download"

    /// One chart: download above the zero line and upload mirrored below it, as in the
    /// dropdown's graph and the approved hover popover.
    public var historyCharts: [HistoryChartSpec] {
        let upload = HistoryLine(
            seriesKey: Self.uploadSeriesKey, label: LocalizedStringResource("Upload", bundle: .networkFeature),
            color: GaugeColor.upload)
        let download = HistoryLine(
            seriesKey: Self.downloadSeriesKey, label: LocalizedStringResource("Download", bundle: .networkFeature),
            color: GaugeColor.download)
        let chart = HistoryChartSpec(
            id: "network", title: Self.displayName, layout: .mirrored(up: download, down: upload),
            scale: .peak(floor: NetworkModel.chartFloor), format: { RateFormat.rate($0) })
        return [chart]
    }

    /// Samples on every tick of `sampler`, starting right away from a fresh baseline.
    /// Calling it again replaces the previous subscription.
    public func start(sampler: Sampler) {
        model.reset()
        subscription = sampler.subscribe { [weak model] in
            await model?.sample()
        }
        localNetwork.start()
        sampleNow()
    }

    /// Stops sampling and watching for network changes.
    public func stop() {
        subscription?.cancel()
        subscription = nil
        localNetwork.stop()
    }

    /// Reads Wi-Fi state while the detail view is visible, samples at once and, with the
    /// option on, looks up the public addresses not yet cached for this network.
    public func detailDidOpen() {
        model.includeWiFi = true
        isDetailOpen = true
        sampleNow()
        if preferences.showPublicAddress {
            publicAddresses.open(network: model.latest.map(NetworkIdentity.init))
        }
    }

    /// Stops reading Wi-Fi state, which is only shown in the detail view, and cancels
    /// public-address lookups in flight.
    public func detailDidClose() {
        model.includeWiFi = false
        isDetailOpen = false
        publicAddresses.close()
    }

    /// Lets the public addresses notice a network change; they refetch only while open.
    private func snapshotDidArrive(_ snapshot: NetworkSnapshot) {
        guard preferences.showPublicAddress else { return }
        publicAddresses.observe(network: NetworkIdentity(snapshot), isOpen: isDetailOpen)
    }

    /// Asks for Location permission, the only path that does, when the user has just
    /// turned on the Wi-Fi name and the app isn't yet allowed to read it.
    private func preferencesDidChange() {
        publicAddressOptionDidChange()
        let turnedOn = preferences.showWiFiName && !showedWiFiName
        showedWiFiName = preferences.showWiFiName
        guard turnedOn, !locationAccess.isAuthorized else { return }
        locationAccess.requestAccess()
    }

    /// Looks up the public addresses when the option is turned on with the dropdown open,
    /// and forgets them when it is turned off.
    private func publicAddressOptionDidChange() {
        guard preferences.showPublicAddress != showedPublicAddress else { return }
        showedPublicAddress = preferences.showPublicAddress
        if !showedPublicAddress {
            publicAddresses.reset()
        } else if isDetailOpen {
            publicAddresses.open(network: model.latest.map(NetworkIdentity.init))
        }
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
