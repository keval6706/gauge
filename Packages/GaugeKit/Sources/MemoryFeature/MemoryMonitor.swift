import GaugeCore
import GaugeUI
import SwiftUI

/// Memory in use, memory pressure, the breakdown of used memory and the largest processes.
///
/// Copies `CPUMonitor`'s layout: `Reader/` (snapshots and pure calculations), `Model/`
/// (observable state) and `Views/`.
public final class MemoryMonitor: Feature {
    /// Stable identifier, `"memory"`.
    public static let id: FeatureID = "memory"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("Memory", bundle: .memoryFeature)
    /// SF Symbol shown in Settings, `"memorychip"`.
    public static let symbolName = "memorychip"

    /// Bundle identifier of the app "Open Activity Monitor…" opens.
    static let activityMonitorBundleID = "com.apple.ActivityMonitor"

    /// The feature's observable state.
    let model: MemoryModel
    /// The dropdown's options, shared by the detail and settings views.
    let preferences: MemoryPreferences
    private var subscription: SamplerSubscription?
    private var isDetailOpen = false
    private var freshness = HistoryFreshness()

    /// Creates the feature. Pass a custom `reader` only in tests or previews.
    public convenience init(reader: any MemoryReading = SystemMemoryReader()) {
        self.init(reader: reader, preferences: MemoryPreferences())
    }

    /// Creates the feature with its options read from `preferences`.
    init(reader: any MemoryReading, preferences: MemoryPreferences) {
        self.model = MemoryModel(reader: reader)
        self.preferences = preferences
        applyPreferences()
        preferences.onChange = { [weak self] in
            self?.preferencesDidChange()
        }
    }

    /// VM statistics exist on every supported Mac.
    public var isAvailable: Bool { true }

    /// A single "Memory" item showing used memory, available in every menu bar style.
    /// High pressure shows only through the warning colour.
    public var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: "memory", title: Self.displayName, caption: Self.displayName,
            summary: LocalizedStringResource(
                "Memory in use. Turns red when memory pressure is high.", bundle: .memoryFeature),
            symbolName: Self.symbolName, tint: .green, defaultEnabled: true,
            warningRule: .onOff(defaultEnabled: true),
            warningSwitchTitle: LocalizedStringResource(
                "Highlight when memory pressure is high", bundle: .memoryFeature),
            reading: { [model] in Self.menuBarReading(model) })
        return [item]
    }

    /// The menu bar reading for `model`: used memory and its history. The warning value is
    /// 1 at critical pressure, 0 at normal or warning, and `nil` when unknown or unavailable.
    static func menuBarReading(_ model: MemoryModel) -> MenuBarReading {
        let used = model.displayedUsage?.usedFraction
        let warningValue: Double? =
            used == nil ? nil : model.displayedPressure.map { $0 == .critical ? 1 : 0 }
        return MenuBarReading(
            valueText: used.map { Formatters.percent($0) }, fraction: used,
            history: model.history.elements, historyRange: 0...1, warningValue: warningValue)
    }

    /// The popover detail view.
    public var detailView: AnyView {
        AnyView(MemoryDetailContainer(model: model, preferences: preferences))
    }

    /// The dropdown options: how many top processes.
    public var settingsView: AnyView? { AnyView(MemorySettingsView(preferences: preferences)) }

    /// "Open Activity Monitor…".
    public var menuItems: [DropdownMenuItem] {
        let openActivityMonitor = DropdownMenuItem.openApplication(
            id: "activityMonitor", title: LocalizedStringResource("Open Activity Monitor…", bundle: .memoryFeature),
            bundleIdentifier: Self.activityMonitorBundleID)
        return [openActivityMonitor]
    }

    /// The memory history chart: used memory and pressure on a fixed 0 to 100% axis.
    public var historyCharts: [HistoryChartSpec] {
        let used = HistoryLine(
            seriesKey: "memory.used", label: LocalizedStringResource("Used", bundle: .memoryFeature),
            color: GaugeColor.memoryApp)
        let pressure = HistoryLine(
            seriesKey: "memory.pressure", label: LocalizedStringResource("Pressure", bundle: .memoryFeature),
            color: GaugeColor.memoryPressure)
        let chart = HistoryChartSpec(
            id: "memory", title: Self.displayName, layout: .lines([used, pressure]), scale: .fixed(0...1),
            format: { Formatters.percent($0) })
        return [chart]
    }

    /// Used and pressure fractions once per sample; nothing while stopped, stale or unavailable.
    public func historyValues() -> [HistoryValue] {
        guard subscription != nil, model.status == .ok, let usage = model.usage,
            freshness.isFresh(model.sampleStamp)
        else { return [] }
        return [
            HistoryValue("memory.used", usage.usedFraction),
            HistoryValue("memory.pressure", usage.pressureFraction),
        ]
    }

    /// Samples on every tick of `sampler`, starting right away.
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

    /// Starts collecting per-process footprints while the detail view is visible, unless the
    /// Top Processes tile is turned off.
    public func detailDidOpen() {
        isDetailOpen = true
        applyPreferences()
        sampleNow()
    }

    /// Stops collecting per-process footprints, which are only shown in the detail view.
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

/// Reads the process count from the preferences, so the dropdown follows changes made while open.
private struct MemoryDetailContainer: View {
    let model: MemoryModel
    let preferences: MemoryPreferences

    var body: some View {
        MemoryDetailView(model: model, topProcessCount: preferences.topProcessCount)
    }
}
