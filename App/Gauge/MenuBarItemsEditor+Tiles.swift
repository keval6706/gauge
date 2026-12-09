import GaugeCore
import GaugeUI
import SwiftUI

extension MenuBarItemsEditor {
    // MARK: - Tiles

    /// A Shown instance, live in its own options.
    @ViewBuilder func tile(for instance: MenuBarInstance) -> some View {
        if let item = instance.item, let options = model.options(instanceID: instance.id) {
            labelTile(item: item, options: options)
        } else {
            spacerTile(width: model.spacerWidth(id: instance.id))
        }
    }

    /// What an Available tile adds: the item in that style with the default options.
    @ViewBuilder func previewTile(_ payload: Payload, entry: SettingsModel.Entry?) -> some View {
        switch payload {
        case .style(_, let style):
            if let item = entry?.item {
                labelTile(item: item, options: newInstanceOptions(item, style: style))
            }
        case .spacer:
            spacerTile(width: .regular)
        case .instance(let id):
            if let instance = model.instance(id: id) { tile(for: instance) }
        }
    }

    /// A new instance's options in `style`: no value, the standard look, the shared warning.
    func newInstanceOptions(_ item: MenuBarItem, style: MenuBarStyle) -> MenuBarOptions {
        var options = model.options(item)
        options.style = style
        options.showValue = false
        options.appearance = .standard
        return options
    }

    func labelTile(item: MenuBarItem, options: MenuBarOptions) -> some View {
        LiveMenuBarLabel(item: item, options: options)
            .fixedSize()
            .font(.system(size: MenuBarPreview.fontSize))
            .padding(.horizontal, Self.tilePadding)
            .frame(height: Self.tileHeight)
            .menuBarSurface()
    }

    func spacerTile(width: MenuBarSpacerWidth) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            .frame(width: width.points, height: Self.tileHeight / 2)
            .padding(.horizontal, Self.tilePadding)
            .frame(height: Self.tileHeight)
            .menuBarSurface()
    }
}

/// The round + or × on a Menu Bar Items tile. VoiceOver uses the tile's own actions instead.
struct TileBadge: View {
    let systemName: String
    let fill: Color

    static let size: CGFloat = 16

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: Self.size, height: Self.size)
            .background(Circle().fill(fill))
            .accessibilityHidden(true)
    }
}

/// Covers Available while a Shown tile is dragged: letting go there removes it.
/// `isTarget` is true while the pointer is off Shown.
struct RemoveDropZone: View {
    let isTarget: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.red.opacity(isTarget ? 0.12 : 0.06))
            .strokeBorder(
                Color.red.opacity(isTarget ? 0.9 : 0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
            )
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "trash")
                        .font(.title2)
                    Text("Drop here to remove")
                        .font(.headline)
                    Text("Its options are kept for when you add it again.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(.red)
            }
            .background(.background.opacity(0.85), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(-4)
    }
}
