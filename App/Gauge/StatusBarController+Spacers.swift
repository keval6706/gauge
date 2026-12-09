import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

// MARK: - Spacers

extension StatusBarController {
    /// Adds a blank status item for the spacer `id`: fixed width, no dropdown.
    func createSpacer(_ id: String) {
        let statusItem = NSStatusBar.system.statusItem(withLength: settings.spacerWidth(id: id).points)
        if let button = statusItem.button {
            button.setAccessibilityLabel(String(localized: "Spacer"))
            // Clicking it does nothing, and shows nothing.
            (button.cell as? NSButtonCell)?.highlightsBy = []
        }
        spacers[id] = statusItem
        logCreation(id)
    }

    /// Adds `id` to ``creationLog``, keeping only the latest ``creationLogLimit``.
    func logCreation(_ id: String) {
        creationLog = Array((creationLog + [id]).suffix(Self.creationLogLimit))
    }

    /// The spacer status item with `id`, while it is shown; for tests.
    func spacerItem(id: String) -> NSStatusItem? {
        spacers[id]
    }
}

// MARK: - History

extension StatusBarController {
    /// What resting the pointer on `feature`'s dropdown graph does: show its history beside the
    /// dropdown, or nil (the graph stays a plain graph) while history is off, the store isn't
    /// open, or the feature has no history charts. With `itemID`, only the charts of that
    /// item's dropdown are shown.
    func historyHoverAction(for feature: any Feature, itemID: String? = nil) -> ShowHistoryOnHoverAction? {
        let charts = itemID.map(feature.historyCharts(for:)) ?? feature.historyCharts
        guard let historyRecorder, historyRecorder.isEnabled, historyRecorder.isAvailable, !charts.isEmpty else {
            return nil
        }
        return ShowHistoryOnHoverAction(
            feature: type(of: feature).id, charts: charts, selection: historySelection,
            load: HistoryHoverLoading.loader(recorder: historyRecorder)
        ) { [weak self] in
            self?.openSettings()
        }
    }
}
