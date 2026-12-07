import GaugeCore
import GaugeUI
import SwiftUI

/// Overall and per-core CPU load, plus the busiest processes.
///
/// This is the reference feature: new features copy its layout and naming — module
/// `<Name>Feature`, `Feature`-conforming class `<Name>Monitor`, plus:
/// - `Reader/` turns kernel counters into snapshots (`CPUReading`) and snapshots into
///   load figures (pure functions in `CPULoadCalculator.swift`).
/// - `Model/` holds observable state and updates it once per sampler tick.
/// - `Views/` render that state; they never read the system themselves.
public final class CPUMonitor: Feature {
    /// Stable identifier, `"cpu"`.
    public static let id: FeatureID = "cpu"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("CPU", bundle: .cpuFeature)
    /// SF Symbol shown in Settings, `"cpu"`.
    public static let symbolName = "cpu"

    /// Bundle identifier of the app "Open Activity Monitor…" opens.
    static let activityMonitorBundleID = "com.apple.ActivityMonitor"

    /// The feature's observable state.
    let model: CPUModel
    /// The dropdown's options, shared by the detail and settings views.
    let preferences: CPUPreferences
    private var subscription: SamplerSubscription?
    private var isDetailOpen = false
    private var freshness = HistoryFreshness()

    /// Creates the feature. Pass a custom `reader` only in tests or previews.
    public convenience init(reader: any CPUReading = SystemCPUReader()) {
        self.init(reader: reader, preferences: CPUPreferences())
    }

    /// Creates the feature with its options read from `preferences`.
    init(reader: any CPUReading, preferences: CPUPreferences) {
        self.model = CPUModel(reader: reader)
        self.preferences = preferences
        applyPreferences()
        // The pattern for Plan 2 features: the monitor owns the preferences and reacts to
        // changes that affect sampling through `onChange`; views observe them directly.
        preferences.onChange = { [weak self] in
            self?.preferencesDidChange()
        }
    }

    /// CPU counters exist on every supported Mac.
    public var isAvailable: Bool { true }

    /// A single "CPU" item showing total load, available in every menu bar style.
    public var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: "cpu", title: Self.displayName, caption: Self.displayName,
            summary: LocalizedStringResource("Total processor load across all cores.", bundle: .cpuFeature),
            symbolName: Self.symbolName, tint: .blue, defaultEnabled: true,
            warningRule: WarningRule(
                comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false),
            formatThreshold: { Formatters.percent($0) },
            reading: { [model] in Self.menuBarReading(model) })
        return [item]
    }

    /// The menu bar reading for `model`: total load, its history, and the load fraction
    /// as the warning value.
    static func menuBarReading(_ model: CPUModel) -> MenuBarReading {
        let total = model.displayedLoad?.total
        return MenuBarReading(
            valueText: total.map { Formatters.percent($0) }, fraction: total,
            history: model.history.elements, historyRange: 0...1, warningValue: total)
    }

    /// The popover detail view.
    public var detailView: AnyView {
        AnyView(CPUDetailView(model: model, preferences: preferences))
    }

    /// The dropdown options: whether to show cores and how many top processes.
    public var settingsView: AnyView? { AnyView(CPUSettingsView(preferences: preferences)) }

    /// "Open Activity Monitor…".
    public var menuItems: [DropdownMenuItem] {
        let openActivityMonitor = DropdownMenuItem.openApplication(
            id: "activityMonitor", title: LocalizedStringResource("Open Activity Monitor…", bundle: .cpuFeature),
            bundleIdentifier: Self.activityMonitorBundleID)
        return [openActivityMonitor]
    }

    /// The CPU history chart: total load on a fixed 0 to 100% axis.
    public var historyCharts: [HistoryChartSpec] {
        let total = HistoryLine(
            seriesKey: "cpu.total", label: LocalizedStringResource("Total", bundle: .cpuFeature),
            color: GaugeColor.userLoad)
        let chart = HistoryChartSpec(
            id: "cpu", title: Self.displayName, layout: .lines([total]), scale: .fixed(0...1),
            format: { Formatters.percent($0) })
        return [chart]
    }

    /// The total load once per sample; nothing while stopped, stale, unavailable or still on the baseline.
    public func historyValues() -> [HistoryValue] {
        guard subscription != nil, model.status == .ok, let total = model.load?.total,
            freshness.isFresh(model.sampleStamp)
        else { return [] }
        return [HistoryValue("cpu.total", total)]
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

    /// Starts collecting per-process times while the detail view is visible, unless the
    /// Top Processes tile is turned off.
    public func detailDidOpen() {
        isDetailOpen = true
        applyPreferences()
        sampleNow()
    }

    /// Stops collecting per-process times, which are only shown in the detail view.
    public func detailDidClose() {
        isDetailOpen = false
        applyPreferences()
    }

    /// Copies the process options into the model: sample processes only while the
    /// detail view is open and the tile lists at least one.
    private func applyPreferences() {
        model.processLimit = preferences.topProcessCount
        model.includeProcesses = isDetailOpen && preferences.topProcessCount > 0
    }

    /// Applies changed options; samples right away when the open dropdown now needs more
    /// process rows than the last sample gathered, so they fill without waiting a tick.
    private func preferencesDidChange() {
        let wasSampling = model.includeProcesses
        let oldLimit = model.processLimit
        applyPreferences()
        if model.includeProcesses, !wasSampling || model.processLimit > oldLimit {
            sampleNow()
        }
    }

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow() {
        Task { [model] in await model.sample() }
    }
}
