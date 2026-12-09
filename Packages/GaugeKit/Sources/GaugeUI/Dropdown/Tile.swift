import SwiftUI

/// A rounded group inside a dropdown, with an optional small-caps title.
///
/// Geometry follows spec §5.1: ≈10 pt continuous corners, the quaternary system fill on the
/// popover's own material, 11 pt inner padding, and no shadow or border. The 10 pt inset
/// and 8 pt gap between tiles come from ``DropdownContainer``.
public struct Tile<Content: View>: View {
    private let title: LocalizedStringResource?
    private let qualifier: String?
    private let content: Content
    @Environment(\.dropdownPalette) private var palette

    /// Creates a tile.
    ///
    /// - Parameters:
    ///   - title: The tile's caption, for example "Top Processes"; `nil` for none.
    ///   - qualifier: Optional right-aligned text beside the title, already localized.
    ///   - content: The tile's contents.
    public init(
        title: LocalizedStringResource?, qualifier: String? = nil, @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.qualifier = qualifier
        self.content = content()
    }

    /// The tile.
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if title != nil || qualifier != nil {
                titleRow
            }
            content
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline) {
            if let title {
                Text(title)
                    .font(.caption.smallCaps().weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            if let qualifier {
                Text(verbatim: qualifier).font(.caption).lineLimit(1)
            }
        }
        .foregroundStyle(titleStyle)
    }

    /// The secondary label colour, or the user's Section Titles colour.
    private var titleStyle: AnyShapeStyle {
        palette.override(DropdownColorWell.sectionTitlesID).map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary)
    }
}
