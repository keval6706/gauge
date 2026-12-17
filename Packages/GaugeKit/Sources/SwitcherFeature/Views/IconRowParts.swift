import SwiftUI

/// One app of the icon row: its icon, larger when selected, its name and a window count.
struct AppTile: View {
    let switcher: AppSwitcher
    let group: IconRowView.AppGroup
    let isSelected: Bool
    let metrics: SwitcherMetrics

    var body: some View {
        let size = isSelected ? metrics.selectedIconSize : metrics.iconSize
        VStack(spacing: 5) {
            Image(nsImage: AppIcons.icon(for: group.first))
                .resizable()
                .frame(width: size, height: size)
                .frame(height: metrics.selectedIconSize, alignment: .bottom)
                .overlay(alignment: .topTrailing) { mark }
            Text(verbatim: group.first.appName)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .lineLimit(1)
                .frame(width: metrics.iconLabelWidth)
        }
        .padding(.vertical, 5)
        .frame(width: metrics.iconTileWidth)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.accentColor.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.92), lineWidth: 1.5))
            }
        }
        .scaleEffect(isSelected ? 1 : 0.96)
        .animation(
            switcher.preferences.instantSelection ? nil : .spring(response: 0.24, dampingFraction: 0.82),
            value: isSelected
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside, let position = group.positions.first {
                switcher.panel.hoveredEntry = group.first
                switcher.hovered(position)
            }
        }
        .onTapGesture { if let position = group.positions.first { switcher.clicked(position) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var accessibilityLabel: Text {
        group.positions.count == 1 ? WindowCard.accessibilityLabel(group.first) : Text(verbatim: group.first.appName)
    }

    /// A window count above one, else a dot for a minimized, fullscreen or parked window.
    @ViewBuilder private var mark: some View {
        if group.positions.count > 1 {
            Text(verbatim: "\(group.positions.count)")
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.accentColor, in: Capsule())
                .offset(x: -2, y: 2)
        } else if group.first.isOnOtherSpace {
            Image(systemName: "rectangle.stack")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 16)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else if group.first.isMinimized || group.first.isFullscreen {
            Circle().fill(Color.accentColor).frame(width: 12, height: 12)
        }
    }
}

/// A window's picture in the Large icons strip.
struct StripCard: View {
    let switcher: AppSwitcher
    let entry: SwitcherWindow
    let position: Int
    let isSelected: Bool
    let metrics: SwitcherMetrics

    /// Room under the picture for the title, and around the picture inside its frame.
    static let titleHeight: CGFloat = 30
    static let inset: CGFloat = 5
    /// No card is narrower than this, so its title and badges still fit.
    static let minimumWidth: CGFloat = 32

    private var image: CGImage? { entry.windowID.flatMap { switcher.previews.images[$0] } }

    /// How wide a card draws: the window's own shape at the strip's height, so it leaves no
    /// empty room beside its picture whatever the window's size. Only a broken size (a window
    /// a few points wide) is kept from drawing a sliver.
    static func width(of entry: SwitcherWindow, image: CGImage?, metrics: SwitcherMetrics) -> CGFloat {
        let size = metrics.stripCardSize
        let height = size.height - titleHeight - 2 * inset
        var aspect: CGFloat?
        if entry.frame.width > 0, entry.frame.height > 0 { aspect = entry.frame.width / entry.frame.height }
        if let image, image.height > 0 { aspect = CGFloat(image.width) / CGFloat(image.height) }
        guard let aspect else { return size.width }
        let width = height * aspect + 2 * inset
        return max(width, minimumWidth).rounded()
    }

    var body: some View {
        let width = Self.width(of: entry, image: image, metrics: metrics)
        let height = metrics.stripCardSize.height - Self.titleHeight
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.06))
                if let image {
                    Image(decorative: image, scale: 2).resizable().scaledToFit().padding(Self.inset)
                } else {
                    Image(nsImage: AppIcons.icon(for: entry)).resizable().frame(
                        width: 66 * metrics.iconScale, height: 66 * metrics.iconScale)
                }
                StateBadges(entry: entry)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .frame(width: width, height: height)
            Text(verbatim: entry.isApp ? String(localized: "No open window", bundle: .module) : entry.displayTitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: width)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : .primary.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(isSelected ? 0.9 : 0), lineWidth: 1.25))
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside {
                switcher.panel.hoveredEntry = entry
                switcher.hovered(position)
            }
        }
        .onTapGesture { switcher.clicked(position) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WindowCard.accessibilityLabel(entry))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A window's title in the Simple list strip.
struct TitleChip: View {
    let switcher: AppSwitcher
    let entry: SwitcherWindow
    let position: Int
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 4) {
            if entry.isMinimized { Image(systemName: "minus.rectangle") }
            if entry.isOnOtherSpace { Image(systemName: "rectangle.stack") }
            Text(verbatim: entry.isApp ? String(localized: "No open window", bundle: .module) : entry.displayTitle)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: SwitcherMetrics.chipMaxWidth)
        .background(
            Capsule().fill(.primary.opacity(0.06))
                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(isSelected ? 0.9 : 0), lineWidth: 1.15))
        )
        .contentShape(Capsule())
        .onHover { inside in
            if inside {
                switcher.panel.hoveredEntry = entry
                switcher.hovered(position)
            }
        }
        .onTapGesture { switcher.clicked(position) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WindowCard.accessibilityLabel(entry))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The shortcuts under the icon row.
struct ShortcutHints: View {
    let switcher: AppSwitcher
    let scope: SessionScope

    var body: some View {
        HStack(spacing: 10) {
            switch scope {
            case .allApps:
                hint(Text("Apps", bundle: .module), switcher.preferences.appsShortcut)
                Divider().frame(height: 12)
                hint(Text("Windows", bundle: .module), switcher.preferences.windowsShortcut)
            case .frontApp:
                hint(Text("Windows", bundle: .module), switcher.preferences.windowsShortcut)
            case .allWindows:
                hint(Text("All windows", bundle: .module), switcher.preferences.allWindowsShortcut)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 28)
        .background(PanelBackground(radius: 14))
        .accessibilityElement(children: .combine)
    }

    private func hint(_ label: Text, _ shortcut: SwitcherShortcut) -> some View {
        HStack(spacing: 5) {
            label.font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            Text(verbatim: shortcut.displayText).font(.system(size: 11, weight: .bold).monospaced())
        }
    }
}
