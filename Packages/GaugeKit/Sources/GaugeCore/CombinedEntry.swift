/// One reading of the Combined menu bar item: a menu bar item template drawn in one style.
///
/// Its ``id``, `"<template id>:<style>"`, is the key of its own look in ``SettingsStore``.
public struct CombinedEntry: Hashable, Sendable, Identifiable {
    /// The id of the menu bar item it shows (see ``MenuBarInstanceID``).
    public let templateID: String
    /// The style it is drawn in, chosen when it is added.
    public let style: MenuBarStyle

    private static let separator: Character = ":"

    /// Creates an entry.
    public init(templateID: String, style: MenuBarStyle) {
        self.templateID = templateID
        self.style = style
    }

    /// Reads an entry from its ``id``; nil when it isn't one.
    public init?(id: String) {
        guard let index = id.lastIndex(of: Self.separator),
            let style = MenuBarStyle(rawValue: String(id[id.index(after: index)...]))
        else { return nil }
        let templateID = String(id[..<index])
        guard !templateID.isEmpty else { return nil }
        self.init(templateID: templateID, style: style)
    }

    /// `"<template id>:<style>"`, for example `"cpu:graph"`.
    public var id: String { "\(templateID)\(Self.separator)\(style.rawValue)" }
}
