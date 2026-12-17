import SwiftUI

/// One window's card: its picture with the app's badge and state marks, its title, and a
/// close button while the pointer is on it.
struct WindowCard: View {
    let switcher: AppSwitcher
    let entry: SwitcherWindow
    let position: Int
    let isSelected: Bool
    let isClosing: Bool
    let metrics: SwitcherMetrics

    @State private var isHovered = false
    @State private var closeHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var minimal: Bool { switcher.preferences.minimalPreviews }

    var body: some View {
        VStack(spacing: SwitcherMetrics.titleGap) {
            thumbnail
            if !minimal { titles }
        }
        .padding(SwitcherMetrics.cardPadding)
        .frame(width: metrics.cardSize.width, height: metrics.cardSize.height)
        .background(selection)
        .scaleEffect(isSelected ? 1 : 0.97)
        .opacity(isClosing ? 0.4 : 1)
        .animation(
            switcher.preferences.instantSelection || reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8),
            value: isSelected
        )
        .contentShape(Rectangle())
        .onHover { inside in
            isHovered = inside
            if inside {
                switcher.panel.hoveredEntry = entry
                switcher.hovered(position)
            }
        }
        .onTapGesture { switcher.clicked(position) }
        .overlay(alignment: .topLeading) { closeButton }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(entry))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { switcher.clicked(position) }
    }

    @ViewBuilder private var selection: some View {
        let shape = RoundedRectangle(cornerRadius: SwitcherMetrics.cardRadius, style: .continuous)
        if isSelected {
            shape.fill(.white.opacity(0.14))
                .overlay(shape.strokeBorder(Color.accentColor, lineWidth: 2))
        }
    }

    private var thumbnail: some View {
        let size =
            minimal
            ? CGSize(
                width: metrics.thumbnailSize.width, height: metrics.cardSize.height - 2 * SwitcherMetrics.cardPadding)
            : metrics.thumbnailSize
        return ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(minimal ? 0 : 0.06))
            picture(size: size)
                .frame(width: size.width, height: size.height)
            if !minimal, hasPicture {
                Image(nsImage: AppIcons.icon(for: entry))
                    .resizable()
                    .frame(width: 32, height: 32)
                    .shadow(color: .black.opacity(0.35), radius: 3)
                    .offset(x: -3, y: 3)
            }
            if !minimal {
                StateBadges(entry: entry)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(7)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var hasPicture: Bool {
        entry.windowID.flatMap { switcher.previews.images[$0] } != nil
    }

    @ViewBuilder private func picture(size: CGSize) -> some View {
        if let window = entry.windowID, let image = switcher.previews.images[window] {
            Image(decorative: image, scale: 2)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(5)
        } else if entry.isApp {
            VStack(spacing: 8) {
                Image(nsImage: AppIcons.icon(for: entry)).resizable().frame(
                    width: 84 * metrics.scale, height: 84 * metrics.scale)
                Text("No open window", bundle: .module)
                    .font(.system(size: 11 * metrics.scale, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        } else {
            Image(nsImage: AppIcons.icon(for: entry))
                .resizable()
                .frame(width: 80 * metrics.scale, height: 80 * metrics.scale)
        }
    }

    private var titles: some View {
        VStack(spacing: 2) {
            ScrollingTitle(
                text: entry.displayTitle, isSelected: isSelected, isHovered: isHovered,
                width: metrics.thumbnailSize.width - 8)
            if let subtitle = entry.subtitle {
                Text(verbatim: subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary.opacity(0.72))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(width: metrics.thumbnailSize.width - 8, height: SwitcherMetrics.titleBand, alignment: .top)
    }

    @ViewBuilder private var closeButton: some View {
        if isHovered && !entry.isApp && !minimal {
            Button {
                switcher.close(entry)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white.opacity(closeHovered ? 0.95 : 0.72), Color(red: 1, green: 0.38, blue: 0.33))
                    .font(.system(size: 19))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .onHover { closeHovered = $0 }
            .padding(6)
            .help(Text("Close window", bundle: .module))
            .accessibilityLabel(Text("Close window", bundle: .module))
            .transition(.opacity.animation(.easeOut(duration: 0.12)))
        }
    }

    /// What VoiceOver reads for an entry.
    static func accessibilityLabel(_ entry: SwitcherWindow) -> Text {
        var parts = [entry.displayTitle]
        if let subtitle = entry.subtitle { parts.append(subtitle) }
        if entry.isApp { parts.append(String(localized: "No open window", bundle: .module)) }
        if entry.isMinimized { parts.append(String(localized: "Minimized", bundle: .module)) }
        if entry.isAppHidden { parts.append(String(localized: "Hidden", bundle: .module)) }
        if entry.isOnOtherSpace { parts.append(String(localized: "Other desktop", bundle: .module)) }
        return Text(verbatim: parts.joined(separator: ", "))
    }
}

/// Small marks for a minimized, fullscreen, hidden or other-desktop window.
struct StateBadges: View {
    let entry: SwitcherWindow

    var body: some View {
        HStack(spacing: 5) {
            if entry.isMinimized { badge("minus.rectangle") }
            if entry.isFullscreen { badge("arrow.up.left.and.arrow.down.right") }
            if entry.isOnOtherSpace { badge("rectangle.stack") }
            if entry.isAppHidden { badge("eye.slash") }
        }
        .accessibilityHidden(true)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white.opacity(0.9))
            .frame(width: 22, height: 20)
            .background(.black.opacity(0.46), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
