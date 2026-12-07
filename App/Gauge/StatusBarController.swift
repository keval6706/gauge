import AppKit
import GaugeCore
import GaugeUI
import OSLog
import SwiftUI

/// Shows one `NSStatusItem` per enabled menu bar item of every available feature,
/// each opening its feature's detail view in a transient popover.
@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    /// A live status item and the feature it belongs to.
    private struct Entry {
        let feature: any Feature
        let statusItem: NSStatusItem
        let hostingView: StatusItemHostingView
        let popover: NSPopover
    }

    private let features: [any Feature]
    private let settings: SettingsStore
    private let sampler: Sampler
    /// Entries keyed by menu bar item id.
    private var entries: [String: Entry] = [:]
    private var startedFeatures: Set<FeatureID> = []

    init(features: [any Feature], settings: SettingsStore, sampler: Sampler) {
        self.features = features
        self.settings = settings
        self.sampler = sampler
        super.init()
    }

    /// Re-reads settings: adds, removes and restyles status items, and starts or
    /// stops each feature depending on whether any of its items is shown.
    func reload() {
        var wanted: Set<String> = []
        for feature in features where feature.isAvailable {
            let shown = feature.menuBarItems.filter {
                settings.isEnabled(itemID: $0.id, default: $0.defaultEnabled)
            }
            for item in shown {
                wanted.insert(item.id)
                show(item, of: feature)
            }
            setRunning(!shown.isEmpty, feature)
        }
        for (id, entry) in entries where !wanted.contains(id) {
            entries[id] = nil
            remove(entry)
        }
        Self.logger.info("Menu bar shows \(self.entries.count, privacy: .public) item(s)")
    }

    private static let logger = Log.logger(category: "app")

    // MARK: - Status items

    private func show(_ item: MenuBarItem, of feature: any Feature) {
        let style = item.storedStyle(in: settings)
        if let entry = entries[item.id] {
            entry.hostingView.rootView = label(for: item, style: style, in: entry.statusItem)
            return
        }
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "gauge.\(item.id)"
        let hostingView = StatusItemHostingView(
            rootView: label(for: item, style: style, in: statusItem))
        if let button = statusItem.button {
            button.setAccessibilityLabel(String(localized: item.title))
            button.target = self
            button.action = #selector(togglePopover(_:))
            hostingView.frame = button.bounds
            hostingView.autoresizingMask = [.width, .height]
            button.addSubview(hostingView)
        }
        entries[item.id] = Entry(
            feature: feature, statusItem: statusItem, hostingView: hostingView,
            popover: makePopover(for: feature))
    }

    /// Tears down a status item that is no longer shown. The entry must already be out of
    /// `entries`; an open popover is closed here and its feature told directly, since the
    /// delegate callback can no longer find the entry.
    private func remove(_ entry: Entry) {
        if entry.popover.isShown {
            entry.popover.delegate = nil
            entry.popover.close()
            entry.feature.detailDidClose()
        }
        entry.hostingView.removeFromSuperview()
        NSStatusBar.system.removeStatusItem(entry.statusItem)
    }

    /// The item's label, resizing the status item to fit whenever its width changes.
    private func label(for item: MenuBarItem, style: MenuBarStyle, in statusItem: NSStatusItem)
        -> AnyView
    {
        AnyView(
            item.label(style)
                .fixedSize()
                .padding(.horizontal, Self.labelPadding)
                .frame(maxHeight: .infinity)
                // Weak: the status item owns this view through its button, so a strong
                // capture would keep removed items (and their SwiftUI graphs) alive.
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { [weak statusItem] width in
                    statusItem?.length = width
                })
    }

    private static let labelPadding: CGFloat = 4

    private func setRunning(_ running: Bool, _ feature: any Feature) {
        let id = type(of: feature).id
        if running, !startedFeatures.contains(id) {
            feature.start(sampler: sampler)
            startedFeatures.insert(id)
        } else if !running, startedFeatures.contains(id) {
            feature.stop()
            startedFeatures.remove(id)
        }
    }

    // MARK: - Popovers

    private func makePopover(for feature: any Feature) -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        let content = PopoverContent(detail: feature.detailView) { [weak popover] in
            popover?.performClose(nil)
        }
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        return popover
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard let entry = entries.values.first(where: { $0.statusItem.button === sender }) else {
            return
        }
        if entry.popover.isShown {
            entry.popover.performClose(sender)
        } else {
            NSApp.activate()
            entry.popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        }
    }

    private func feature(for popover: NSPopover) -> (any Feature)? {
        entries.values.first { $0.popover === popover }?.feature
    }

    func popoverDidShow(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover else { return }
        feature(for: popover)?.detailDidOpen()
    }

    func popoverDidClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover else { return }
        feature(for: popover)?.detailDidClose()
    }
}

/// Hosts a SwiftUI label inside a status item button without swallowing its clicks.
final class StatusItemHostingView: NSHostingView<AnyView> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
