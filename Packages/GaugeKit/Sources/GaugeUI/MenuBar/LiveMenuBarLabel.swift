import SwiftUI

/// A ``MenuBarLabel`` that stays live: it calls the item's `reading` closure in `body`,
/// so Observation re-renders it whenever the feature's model changes.
///
/// Use this wherever an item is shown for real (the status bar, the Settings preview);
/// use ``MenuBarLabel`` directly only with a fixed reading.
public struct LiveMenuBarLabel: View {
    private let item: MenuBarItem
    private let options: MenuBarOptions
    private let onReadingChange: (@MainActor (MenuBarReading) -> Void)?

    /// Creates a live label. `onReadingChange` is called with the first reading and
    /// every different one after it, for example to mirror the value into AppKit.
    public init(
        item: MenuBarItem,
        options: MenuBarOptions,
        onReadingChange: (@MainActor (MenuBarReading) -> Void)? = nil
    ) {
        self.item = item
        self.options = options
        self.onReadingChange = onReadingChange
    }

    /// The label for the item's current reading.
    public var body: some View {
        let reading = item.reading()
        MenuBarLabel(item: item, reading: reading, options: options)
            .onChange(of: reading, initial: true) { _, new in onReadingChange?(new) }
    }
}
