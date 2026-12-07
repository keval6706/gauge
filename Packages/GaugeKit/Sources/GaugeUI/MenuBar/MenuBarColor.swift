import SwiftUI

/// The menu bar's single colour: the foreground, or system red when the item warns.
/// Every menu bar graphic and value uses this, so the rule lives in one place.
func menuBarColor(isWarning: Bool) -> Color { isWarning ? .red : .primary }
