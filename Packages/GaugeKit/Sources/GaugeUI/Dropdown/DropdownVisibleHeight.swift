import SwiftUI

extension EnvironmentValues {
    /// The visible height (`NSScreen.visibleFrame.height`) of the screen the dropdown opens on.
    ///
    /// The app sets this from the status item's screen each time a popover is shown, so a
    /// ``DropdownContainer`` created with a `nil` `maxHeight` caps itself for the right
    /// display. When it is `nil` the container falls back to the main screen.
    @Entry public var dropdownVisibleHeight: CGFloat?

    /// How many ``MenuItemRow``s the app shows below the dropdown, including its own items.
    ///
    /// The app sets this with the popover's menu items, so a ``DropdownContainer`` created
    /// without a `menuItemCount` leaves room for them. When it is `nil` the container assumes 2.
    @Entry public var dropdownMenuItemCount: Int?
}
