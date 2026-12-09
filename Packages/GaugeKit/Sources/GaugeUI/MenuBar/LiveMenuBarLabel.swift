import SwiftUI

/// A ``MenuBarLabel`` that stays live: it calls the item's `reading` closure in `body`,
/// so Observation re-renders it whenever the feature's model changes.
///
/// Use this wherever an item is shown for real (the status bar, the Settings preview);
/// use ``MenuBarLabel`` directly only with a fixed reading.
public struct LiveMenuBarLabel: View {
    private let item: MenuBarItem
    private let options: MenuBarOptions
    private let followsStyleOverride: Bool
    private let onReadingChange: (@MainActor (MenuBarReading) -> Void)?

    /// Creates a live label. `onReadingChange` is called with the first reading and
    /// every different one after it, for example to mirror the value into AppKit. With
    /// `followsStyleOverride` (the menu bar itself), the item's
    /// ``MenuBarItem/styleOverride`` replaces the style of `options`; Settings' tiles leave it
    /// off so each shows the style it stands for.
    public init(
        item: MenuBarItem,
        options: MenuBarOptions,
        followsStyleOverride: Bool = false,
        onReadingChange: (@MainActor (MenuBarReading) -> Void)? = nil
    ) {
        self.item = item
        self.options = options
        self.followsStyleOverride = followsStyleOverride
        self.onReadingChange = onReadingChange
    }

    /// The label for the item's current reading.
    public var body: some View {
        let reading = item.reading()
        MenuBarLabel(item: item, reading: reading, options: followsStyleOverride ? item.liveOptions(options) : options)
            .onChange(of: reading, initial: true) { _, new in onReadingChange?(new) }
    }
}
