import SwiftUI

/// A Settings page that belongs to a feature rather than to one of its menu bar items.
@MainActor
public struct FeatureSettingsPage {
    /// The page's name in the sidebar and its header.
    public let title: LocalizedStringResource
    /// SF Symbol of the page's sidebar tile.
    public let symbolName: String
    /// Colour of the page's sidebar tile.
    public let tint: Color
    /// One sentence under the page's title.
    public let summary: LocalizedStringResource
    /// The page's sections, placed in a grouped `Form`.
    public let content: AnyView

    /// Creates a feature's Settings page.
    public init(
        title: LocalizedStringResource, symbolName: String, tint: Color,
        summary: LocalizedStringResource, content: AnyView
    ) {
        self.title = title
        self.symbolName = symbolName
        self.tint = tint
        self.summary = summary
        self.content = content
    }
}
