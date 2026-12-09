import SwiftUI

/// A dropdown drawn as a summary block of the Combined dropdown: its first shown section only,
/// without its header (the Combined dropdown draws the module's name above it).
///
/// The Combined dropdown sets `\.isDropdownSummary` on ``Feature/combinedSummary``; a detail view
/// passes its visible tiles through ``tiles(_:isSummary:)`` and ``DropdownContainer`` leaves out
/// the header and the scrolling.
public enum DropdownSummary {
    /// `tiles` as the dropdown shows them: all of them, or only the first in a summary.
    public static func tiles<Tile>(_ tiles: [Tile], isSummary: Bool) -> [Tile] {
        isSummary ? Array(tiles.prefix(1)) : tiles
    }
}

extension EnvironmentValues {
    /// Whether the dropdown is drawn as a summary block of the Combined dropdown.
    @Entry public var isDropdownSummary = false
}
