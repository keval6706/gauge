import AppKit
import SwiftUI

/// Sizes of the switcher's panel and cards, at a preview size.
struct SwitcherMetrics {
    let scale: CGFloat

    // MARK: Window previews

    var cardSize: CGSize { CGSize(width: 288 * scale, height: 214 * scale) }
    static let cardPadding: CGFloat = 10
    static let titleGap: CGFloat = 7
    static let titleBand: CGFloat = 31
    var spacing: CGFloat { 12 * scale }
    var padding: CGFloat { 20 * scale }
    static let panelRadius: CGFloat = 24
    static let cardRadius: CGFloat = 14

    var thumbnailSize: CGSize {
        CGSize(
            width: cardSize.width - 2 * Self.cardPadding,
            height: cardSize.height - 2 * Self.cardPadding - Self.titleGap - Self.titleBand)
    }

    /// The share of the screen the panel may cover.
    static let widthShare: CGFloat = 0.92
    static let heightShare: CGFloat = 0.85

    /// How many cards fit across `visible`.
    func cardsAcross(_ visible: CGRect) -> Int {
        let usable = visible.width * Self.widthShare - 2 * padding + spacing
        return max(1, Int(usable / (cardSize.width + spacing)))
    }

    /// The tallest the card area may be before it scrolls.
    func maximumGridHeight(_ visible: CGRect) -> CGFloat {
        visible.height * Self.heightShare - 2 * padding
    }

    // MARK: Large icons and Simple list

    /// The icon row caps the preview size, so its icons never grow huge.
    var iconScale: CGFloat { min(scale, 1.15) }
    var iconSize: CGFloat { 68 * iconScale }
    var selectedIconSize: CGFloat { 78 * iconScale }
    var iconLabelWidth: CGFloat { max(selectedIconSize + 12, 86 * iconScale) }
    var iconTileWidth: CGFloat { iconLabelWidth + 12 }
    var stripCardSize: CGSize { CGSize(width: 220 * iconScale, height: 164 * iconScale) }
    static let chipMaxWidth: CGFloat = 180
}

/// App icons by bundle path, kept so cards don't ask the Finder every time.
@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for entry: SwitcherWindow) -> NSImage {
        let path = entry.bundleURL?.path ?? ""
        if let icon = cache[path] { return icon }
        let icon =
            path.isEmpty
            ? NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
            : NSWorkspace.shared.icon(forFile: path)
        cache[path] = icon
        return icon
    }
}
