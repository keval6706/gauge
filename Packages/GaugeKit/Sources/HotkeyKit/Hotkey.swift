import KeyboardShortcuts

/// A global keyboard shortcut: a key and its modifiers, in Carbon's codes (the form the
/// system registers hotkeys in and `KeyboardShortcuts` stores).
public struct Hotkey: Hashable, Sendable {
    /// The key's Carbon virtual key code, for example 40 for K.
    public let carbonKeyCode: Int
    /// The modifiers as Carbon flags (`cmdKey`, `optionKey`, …).
    public let carbonModifiers: Int

    /// The hotkey for a key code and modifiers.
    public init(carbonKeyCode: Int, carbonModifiers: Int) {
        self.carbonKeyCode = carbonKeyCode
        self.carbonModifiers = carbonModifiers
    }

    init(_ shortcut: KeyboardShortcuts.Shortcut) {
        self.init(carbonKeyCode: shortcut.carbonKeyCode, carbonModifiers: shortcut.carbonModifiers)
    }

    var shortcut: KeyboardShortcuts.Shortcut {
        KeyboardShortcuts.Shortcut(carbonKeyCode: carbonKeyCode, carbonModifiers: carbonModifiers)
    }

    /// How menus write it, for example "⌥⌘K", for the current keyboard layout.
    @MainActor public var displayText: String {
        shortcut.description
    }

    /// The first of `names`, other than `name`, whose hotkey (read with `hotkey`) is
    /// `hotkey`: the one that already uses it. Nil when none does.
    public static func owner(
        of hotkey: Hotkey, among names: [String], except name: String, hotkey lookup: (String) -> Hotkey?
    ) -> String? {
        names.first { $0 != name && lookup($0) == hotkey }
    }
}
