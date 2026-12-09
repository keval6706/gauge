import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// How full the startup disk is, plus disk activity and every mounted volume.
///
/// Off by default. Laid out like ``CPUMonitor``'s module: `Reader/` turns `SystemKit`
/// readings into snapshots, `Model/` keeps observable state, `Views/` render it.
public final class DiskMonitor: Feature {
    /// Stable identifier, `"disk"`.
    public static let id: FeatureID = "disk"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("Disk", bundle: .diskFeature)
    /// SF Symbol shown in Settings, `"internaldrive"`.
    public static let symbolName = "internaldrive"

    /// Bundle identifier of the app "Open Disk Utility…" opens.
    static let diskUtilityBundleID = "com.apple.DiskUtility"
    /// Workspace notifications after which the volume list is re-read at once.
    private static let volumeNotifications = [
        NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
        NSWorkspace.didRenameVolumeNotification,
    ]

    /// The feature's observable state.
    let model: DiskModel
    private let notificationCenter: NotificationCenter
    private var subscription: SamplerSubscription?
    private var observers: [any NSObjectProtocol] = []
    private var freshness = HistoryFreshness()

    /// Creates the feature. Pass a custom `reader` only in tests or previews.
    public convenience init(reader: any DiskReading = SystemDiskReader()) {
        self.init(reader: reader, notificationCenter: NSWorkspace.shared.notificationCenter)
    }

    /// Creates the feature, observing mounts on `notificationCenter`.
    init(reader: any DiskReading, notificationCenter: NotificationCenter) {
        self.model = DiskModel(reader: reader)
        self.notificationCenter = notificationCenter
    }

    /// Every Mac has a startup disk.
    public var isAvailable: Bool { true }

    /// A single "Disk" item showing how full the startup volume is; off by default.
    public var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: "disk", title: Self.displayName, caption: Self.displayName,
            shortCaption: LocalizedStringResource("DSK", bundle: .diskFeature),
            summary: LocalizedStringResource("How full the startup disk is.", bundle: .diskFeature),
            symbolName: Self.symbolName, tint: .gray, defaultEnabled: false,
            warningRule: WarningRule(
                comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false),
            formatThreshold: { Formatters.percent($0) },
            reading: { [model] in Self.menuBarReading(model) })
        return [item]
    }

    /// The menu bar reading for `model`: the startup volume's used fraction and its history.
    static func menuBarReading(_ model: DiskModel) -> MenuBarReading {
        let used = model.displayedStartupVolume?.usedFraction
        return MenuBarReading(
            valueText: used.map { Formatters.percent($0) }, fraction: used, history: model.usedHistory.elements,
            historyRange: 0...1, warningValue: used)
    }

    /// The popover detail view.
    public var detailView: AnyView { AnyView(DiskDetailView(model: model)) }

    /// No dropdown options.
    public var settingsView: AnyView? { nil }

    /// "Open Disk Utility…".
    public var menuItems: [DropdownMenuItem] {
        let openDiskUtility = DropdownMenuItem.openApplication(
            id: "diskUtility", title: LocalizedStringResource("Open Disk Utility…", bundle: .diskFeature),
            bundleIdentifier: Self.diskUtilityBundleID)
        return [openDiskUtility]
    }

    /// The disk history chart: reads above the zero line, writes below. Volume fullness is never recorded.
    public var historyCharts: [HistoryChartSpec] {
        let read = HistoryLine(
            seriesKey: "disk.read", label: LocalizedStringResource("Read", bundle: .diskFeature),
            color: GaugeColor.diskRead)
        let write = HistoryLine(
            seriesKey: "disk.write", label: LocalizedStringResource("Write", bundle: .diskFeature),
            color: GaugeColor.diskWrite)
        let chart = HistoryChartSpec(
            id: "disk", title: Self.displayName, layout: .mirrored(up: read, down: write),
            scale: .peak(floor: DiskActivityTile.peakFloor), format: { Formatters.bytesPerSecond($0) })
        return [chart]
    }

    /// Read and write rates once per sample; nothing while stopped, stale, unavailable or still on the baseline.
    public func historyValues() -> [HistoryValue] {
        guard subscription != nil, model.activityStatus == .ok, let rates = model.rates,
            freshness.isFresh(model.sampleStamp)
        else { return [] }
        return [
            HistoryValue("disk.read", rates.readBytesPerSecond),
            HistoryValue("disk.write", rates.writeBytesPerSecond),
        ]
    }

    /// Samples on every tick of `sampler`, starting right away from a fresh baseline, and
    /// re-reads the volume list whenever one mounts, unmounts or is renamed while the
    /// dropdown is open (while closed, the list is only marked stale). Calling it again
    /// replaces the previous subscription and observers.
    public func start(sampler: Sampler) {
        stop()
        model.reset()
        subscription = sampler.subscribe { [weak model] in
            await model?.sample()
        }
        observers = Self.volumeNotifications.map { name in
            notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak model] _ in
                MainActor.assumeIsolated {
                    guard let model else { return }
                    model.volumesDidChange()
                    if model.isDetailOpen {
                        Task { await model.sample() }
                    }
                }
            }
        }
        sampleNow()
    }

    /// Stops sampling and observing mounts.
    public func stop() {
        subscription?.cancel()
        subscription = nil
        observers.forEach(notificationCenter.removeObserver)
        observers = []
    }

    /// Reads the full volume list now, then every 30 seconds while the dropdown is open.
    public func detailDidOpen() {
        model.isDetailOpen = true
        sampleNow()
    }

    /// Goes back to reading only the startup volume, every 30 seconds.
    public func detailDidClose() {
        model.isDetailOpen = false
    }

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow() {
        Task { [model] in await model.sample() }
    }
}
