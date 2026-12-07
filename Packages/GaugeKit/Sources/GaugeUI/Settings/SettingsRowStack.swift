import AppKit
import SwiftUI

/// Stacks the rows of a settings group top to bottom, padding each one and drawing a
/// hairline separator between neighbours, like the rows of a grouped `Form` section.
///
/// Every view in `content` is one row, including each view a `ForEach`, `Group` or
/// `AnyView` expands into, so rows supplied by a feature's settings view are separated
/// too. A row's content is placed at its leading inset and centred vertically. Rows use
/// `standardInsets` and are at least `minimumRowHeight` tall unless they set their own
/// padding with `settingsRowInsets(_:)`.
///
/// Built on the public `Layout` protocol, so it works the same on every supported macOS.
public struct SettingsRows<Content: View>: View {
    /// The most separators a group draws; rows past this many have no separator above.
    static var separatorCapacity: Int { 24 }

    private let content: Content
    @Environment(\.displayScale) private var displayScale

    /// Creates the rows.
    ///
    /// - Parameter content: The rows, one view each.
    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    /// The stacked rows with separators.
    public var body: some View {
        SettingsRowStack(displayScale: displayScale) {
            content
            // A pool of separators; the layout shows one between each pair of rows and
            // gives the rest no size. (Layout can place views but not create them.)
            ForEach(0..<Self.separatorCapacity, id: \.self) { _ in
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .layoutValue(key: SettingsRowStack.IsSeparator.self, value: true)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// Replaces the padding a settings row gets inside `SettingsRows`, for content that
    /// sets its own margins (a preview strip, a block of tiles). The row then has no
    /// minimum height.
    ///
    /// - Parameter insets: The space between the row's edges and its content.
    public func settingsRowInsets(_ insets: EdgeInsets) -> some View {
        layoutValue(key: SettingsRowStack.RowInsets.self, value: insets)
    }
}

/// The layout behind `SettingsRows`: places rows and the separators between them.
public struct SettingsRowStack: Layout {
    /// The padding of a row that doesn't set its own: 12 pt at the sides, 7 pt above and
    /// below, which makes a row with a regular pop-up button 38 pt tall.
    public static let standardInsets = EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)
    /// The shortest a row with standard padding is drawn, so a row of plain text is as
    /// tall as a row with a switch.
    public static let minimumRowHeight: CGFloat = 36

    /// Marks the separator views in the stack's content.
    struct IsSeparator: LayoutValueKey {
        static let defaultValue = false
    }

    /// A row's own padding, or `nil` for `standardInsets`.
    struct RowInsets: LayoutValueKey {
        static let defaultValue: EdgeInsets? = nil
    }

    /// A row's frame and the frame of its content, in the stack's coordinates.
    public struct RowFrame: Equatable, Sendable {
        /// The whole row, including its padding.
        public var row: CGRect
        /// The row's content.
        public var content: CGRect
    }

    /// The backing scale of the window the stack is drawn in.
    public let displayScale: CGFloat

    /// Creates the layout.
    ///
    /// - Parameter displayScale: The hosting window's backing scale (the environment's
    ///   `displayScale`), so separators are one device pixel thick on that display.
    public init(displayScale: CGFloat) {
        self.displayScale = displayScale
    }

    /// One device pixel at `displayScale`; half a point when the scale isn't known yet.
    public static func hairlineWidth(displayScale: CGFloat) -> CGFloat {
        1 / (displayScale > 0 ? displayScale : 2)
    }

    /// The width offered to a row's content: the row's width less its side insets.
    public static func contentWidth(rowWidth: CGFloat, insets: EdgeInsets?) -> CGFloat {
        let insets = insets ?? standardInsets
        return max(0, rowWidth - insets.leading - insets.trailing)
    }

    /// Where each row and its content go, given the content sizes and each row's own
    /// insets (`nil` for the standard ones), for a stack `width` points wide.
    public static func frames(contentSizes: [CGSize], insets: [EdgeInsets?], width: CGFloat) -> [RowFrame] {
        var rowTop: CGFloat = 0
        return zip(contentSizes, insets).map { size, custom in
            let padding = custom ?? standardInsets
            let padded = size.height + padding.top + padding.bottom
            let height = custom == nil ? max(minimumRowHeight, padded) : padded
            let contentY = custom == nil ? rowTop + (height - size.height) / 2 : rowTop + padding.top
            let frame = RowFrame(
                row: CGRect(x: 0, y: rowTop, width: width, height: height),
                content: CGRect(x: padding.leading, y: contentY, width: size.width, height: size.height))
            rowTop += height
            return frame
        }
    }

    /// The stack's size: as wide as offered (or its widest row) and as tall as its rows.
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = subviews.filter { !$0[IsSeparator.self] }
        let width = proposal.width ?? idealWidth(rows)
        let frames = Self.frames(for: rows, width: width)
        return CGSize(width: width, height: frames.last?.row.maxY ?? 0)
    }

    /// Places the rows, then one separator along the bottom of every row but the last.
    public func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let rows = subviews.filter { !$0[IsSeparator.self] }
        let separators = subviews.filter { $0[IsSeparator.self] }
        let frames = Self.frames(for: rows, width: bounds.width)
        for (row, frame) in zip(rows, frames) {
            row.place(
                at: CGPoint(x: bounds.minX + frame.content.minX, y: bounds.minY + frame.content.minY),
                proposal: ProposedViewSize(frame.content.size))
        }
        let hairline = Self.hairlineWidth(displayScale: displayScale)
        for (index, separator) in separators.enumerated() {
            guard index < frames.count - 1 else {
                separator.place(at: bounds.origin, proposal: .zero)
                continue
            }
            let bottom = frames[index].row.maxY
            separator.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + bottom - hairline),
                proposal: ProposedViewSize(width: bounds.width, height: hairline))
        }
    }

    private static func frames(for rows: [LayoutSubview], width: CGFloat) -> [RowFrame] {
        let insets = rows.map { $0[RowInsets.self] }
        let sizes = zip(rows, insets).map { row, custom in
            let contentWidth = contentWidth(rowWidth: width, insets: custom)
            let size = row.sizeThatFits(ProposedViewSize(width: contentWidth, height: nil))
            return CGSize(width: min(size.width, contentWidth), height: size.height)
        }
        return frames(contentSizes: sizes, insets: insets, width: width)
    }

    private func idealWidth(_ rows: [LayoutSubview]) -> CGFloat {
        rows.map { row in
            let insets = row[RowInsets.self] ?? Self.standardInsets
            return row.sizeThatFits(.unspecified).width + insets.leading + insets.trailing
        }.max() ?? 0
    }
}
