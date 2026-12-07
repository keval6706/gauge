import AppKit
import SwiftUI

/// The frame of every dropdown: a 320 pt column with the header pinned above the tiles.
///
/// The container is exactly as tall as its content until that would exceed
/// ``maxHeight(forVisibleHeight:)`` of the screen; past that the tiles scroll under the
/// pinned header. Tiles are inset 10 pt from the edges with an 8 pt gap between them.
public struct DropdownContainer<Header: View, Content: View>: View {
    /// The popover's content width.
    public static var width: CGFloat { 320 }

    private let header: Header
    private let content: Content
    private let maxHeightOverride: CGFloat?
    @State private var headerHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0

    /// Creates a dropdown.
    ///
    /// - Parameters:
    ///   - maxHeight: The tallest the dropdown may be; `nil` derives it from the main screen's
    ///     visible height with ``maxHeight(forVisibleHeight:)``.
    ///   - header: Usually a ``DropdownHeader``.
    ///   - content: The tiles, stacked vertically.
    public init(
        maxHeight: CGFloat? = nil, @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content
    ) {
        self.maxHeightOverride = maxHeight
        self.header = header()
        self.content = content()
    }

    /// The tallest a dropdown may be on a screen whose visible height is `visibleHeight`:
    /// 80 pt less (room for the menu bar, the popover arrow and the menu items), never below 200 pt.
    public nonisolated static func maxHeight(forVisibleHeight visibleHeight: CGFloat) -> CGFloat {
        max(visibleHeight - 80, 200)
    }

    private var maxHeight: CGFloat {
        maxHeightOverride ?? Self.maxHeight(forVisibleHeight: NSScreen.main?.visibleFrame.height ?? 800)
    }

    /// The height available to the tiles once the header is placed.
    private var tilesHeight: CGFloat {
        min(contentHeight, max(maxHeight - headerHeight, 0))
    }

    /// The dropdown.
    public var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { headerHeight = $0 })
            ScrollView(.vertical) {
                VStack(spacing: 8) {
                    content
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { contentHeight = $0 })
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: tilesHeight)
        }
        .frame(width: Self.width)
    }
}
