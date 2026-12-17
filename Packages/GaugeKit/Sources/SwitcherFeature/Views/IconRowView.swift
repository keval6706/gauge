import AppKit
import SwiftUI

/// Large icons and Simple list: one icon per app in a row, with the selected app's windows
/// above it, as pictures (Large icons) or as titles (Simple list).
struct IconRowView: View {
    let switcher: AppSwitcher
    let session: SessionState
    let metrics: SwitcherMetrics
    let showsPreviews: Bool

    /// One app of the row and its entries' positions in the list.
    struct AppGroup: Identifiable {
        let pid: pid_t
        let first: SwitcherWindow
        let positions: [Int]
        var id: pid_t { pid }
    }

    var body: some View {
        let groups = Self.groups(session.shown)
        let selectedPID = session.selected?.pid
        VStack(spacing: 10) {
            if let selected = session.selected, let group = groups.first(where: { $0.pid == selectedPID }) {
                windowsStrip(group, selected: selected)
            }
            if groups.isEmpty {
                Text("No matches", bundle: .module)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .padding(20)
                    .background(PanelBackground(radius: 20))
            } else {
                row(groups, selectedPID: selectedPID)
            }
            if switcher.preferences.showsHints { ShortcutHints(switcher: switcher, scope: session.scope) }
        }
        .padding(24)
    }

    /// The row of app icons; apps with no open window come after a divider.
    private func row(_ groups: [AppGroup], selectedPID: pid_t?) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        if index > 0, group.first.isApp, !groups[index - 1].first.isApp {
                            Divider().frame(height: metrics.selectedIconSize).padding(.horizontal, 6)
                        }
                        AppTile(
                            switcher: switcher, group: group, isSelected: group.pid == selectedPID, metrics: metrics
                        )
                        .id(group.pid)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            .frame(maxWidth: (switcher.panel.screen?.visibleFrame.width ?? 1200) * 0.96)
            .fixedSize(horizontal: !overflows(groups), vertical: true)
            .background(PanelBackground(radius: 20))
            .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
            .onChange(of: selectedPID) { _, pid in if let pid { proxy.scrollTo(pid) } }
        }
    }

    private func overflows(_ groups: [AppGroup]) -> Bool {
        let width = CGFloat(groups.count) * (metrics.iconTileWidth + 4)
        return width > (switcher.panel.screen?.visibleFrame.width ?? 1200) * 0.96
    }

    /// The selected app's windows, as pictures or as title chips.
    private func windowsStrip(_ group: AppGroup, selected: SwitcherWindow) -> some View {
        // The header takes the windows' width too, its title truncating, so neither leaves room.
        let width = max(
            stripWidth(group.positions.map { session.shown[$0] }), Self.headerWidth(group.first.appName))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(nsImage: AppIcons.icon(for: group.first)).resizable().frame(width: 20, height: 20)
                Text(verbatim: group.first.appName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .layoutPriority(1)
                if !selected.isApp {
                    Text(verbatim: selected.displayTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Text(verbatim: "\(group.positions.count)")
                    .font(.system(size: 11).monospacedDigit())
                    .padding(.horizontal, 7)
                    .background(.primary.opacity(0.08), in: Capsule())
            }
            .frame(width: width)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: showsPreviews ? 10 : 6) {
                    ForEach(group.positions, id: \.self) { position in
                        let entry = session.shown[position]
                        if showsPreviews {
                            StripCard(
                                switcher: switcher, entry: entry, position: position,
                                isSelected: position == session.selection, metrics: metrics)
                        } else {
                            TitleChip(
                                switcher: switcher, entry: entry, position: position,
                                isSelected: position == session.selection)
                        }
                    }
                }
            }
            .frame(width: min(stripWidth(group.positions.map { session.shown[$0] }), width))
            .frame(maxWidth: .infinity)
        }
        .frame(width: width)
        .padding(showsPreviews ? 12 : 10)
        .fixedSize()
        .background(PanelBackground(radius: showsPreviews ? 18 : 15))
        .shadow(color: .black.opacity(0.24), radius: 10, y: 5)
    }

    /// The width of the selected app's windows: just enough for them, so one window leaves no
    /// empty room beside it, and scrolling once they'd be wider than most of the screen.
    private func stripWidth(_ entries: [SwitcherWindow]) -> CGFloat {
        let gap: CGFloat = showsPreviews ? 10 : 6
        let items = entries.map { entry in
            showsPreviews
                ? StripCard.width(
                    of: entry, image: entry.windowID.flatMap { switcher.previews.images[$0] }, metrics: metrics)
                    + 16
                : Self.chipWidth(entry)
        }
        let needed = items.reduce(0, +) + CGFloat(max(entries.count - 1, 0)) * gap
        let limit = (switcher.panel.screen?.visibleFrame.width ?? 1200) * 0.9
        return min(max(needed, 1), limit)
    }

    /// The narrowest the strip's title line can be: the app's icon, name and window count.
    /// The window's title truncates to fit what's left.
    static func headerWidth(_ appName: String) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        let name = (appName as NSString).size(withAttributes: [.font: font]).width
        return ceil(20 + 8 + name + 8 + 28)
    }

    /// How wide a title chip draws: its text, marks and padding, at most the chip limit.
    static func chipWidth(_ entry: SwitcherWindow) -> CGFloat {
        let title = entry.isApp ? String(localized: "No open window", bundle: .module) : entry.displayTitle
        let font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        let text = (title as NSString).size(withAttributes: [.font: font]).width
        let marks = CGFloat((entry.isMinimized ? 1 : 0) + (entry.isOnOtherSpace ? 1 : 0)) * 18
        return min(ceil(text) + marks + 18, SwitcherMetrics.chipMaxWidth)
    }

    /// The shown entries grouped by app, in the order apps first appear.
    static func groups(_ entries: [SwitcherWindow]) -> [AppGroup] {
        var order: [pid_t] = []
        var positions: [pid_t: [Int]] = [:]
        for (position, entry) in entries.enumerated() {
            if positions[entry.pid] == nil { order.append(entry.pid) }
            positions[entry.pid, default: []].append(position)
        }
        return order.compactMap { pid in
            guard let list = positions[pid], let first = list.first else { return nil }
            return AppGroup(pid: pid, first: entries[first], positions: list)
        }
    }
}
