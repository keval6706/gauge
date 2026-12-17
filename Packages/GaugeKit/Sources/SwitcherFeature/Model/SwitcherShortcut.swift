import CoreGraphics
import Foundation
import HotkeyKit

/// A switcher shortcut: a key held with modifiers, such as ⌘Tab.
struct SwitcherShortcut: Hashable, Sendable, Codable {
    /// Carbon virtual key code (48 is Tab, 50 is the key left of 1).
    let keyCode: UInt16
    let modifiers: Modifiers

    /// The modifier keys of a shortcut.
    struct Modifiers: OptionSet, Hashable, Sendable, Codable {
        let rawValue: Int
        static let command = Modifiers(rawValue: 1 << 0)
        static let option = Modifiers(rawValue: 1 << 1)
        static let control = Modifiers(rawValue: 1 << 2)
        static let shift = Modifiers(rawValue: 1 << 3)

        /// The modifiers held in an event's flags.
        init(flags: CGEventFlags) {
            var modifiers: Modifiers = []
            if flags.contains(.maskCommand) { modifiers.insert(.command) }
            if flags.contains(.maskAlternate) { modifiers.insert(.option) }
            if flags.contains(.maskControl) { modifiers.insert(.control) }
            if flags.contains(.maskShift) { modifiers.insert(.shift) }
            self = modifiers
        }

        init(rawValue: Int) { self.rawValue = rawValue }

        /// The modifiers of Carbon-style flags, as macOS stores its own shortcuts.
        init(carbon: UInt32) {
            var modifiers: Modifiers = []
            if carbon & 0x10_0000 != 0 { modifiers.insert(.command) }
            if carbon & 0x8_0000 != 0 { modifiers.insert(.option) }
            if carbon & 0x4_0000 != 0 { modifiers.insert(.control) }
            if carbon & 0x2_0000 != 0 { modifiers.insert(.shift) }
            self = modifiers
        }
    }

    static let tabKey: UInt16 = 48
    static let graveKey: UInt16 = 50

    static let appsDefault = SwitcherShortcut(keyCode: tabKey, modifiers: .command)
    static let windowsDefault = SwitcherShortcut(keyCode: graveKey, modifiers: .command)
    static let allWindowsDefault = SwitcherShortcut(keyCode: tabKey, modifiers: .option)

    /// Whether Shift steps backwards with this shortcut: only when it isn't part of it.
    var shiftGoesBack: Bool { !modifiers.contains(.shift) }

    /// Whether a key press with `held` modifiers is this shortcut, forwards or (with an extra
    /// Shift) backwards.
    func matches(keyCode: UInt16, held: Modifiers) -> Bool {
        guard keyCode == self.keyCode else { return false }
        return held == modifiers || (shiftGoesBack && held == modifiers.union(.shift))
    }

    /// Whether all of this shortcut's modifiers are still held.
    func isHeld(_ held: Modifiers) -> Bool {
        held.isSuperset(of: modifiers)
    }

    /// The shortcut as menus write it, such as "⌘Tab".
    @MainActor var displayText: String {
        let carbon =
            (modifiers.contains(.command) ? 0x100 : 0) | (modifiers.contains(.shift) ? 0x200 : 0)
            | (modifiers.contains(.option) ? 0x800 : 0) | (modifiers.contains(.control) ? 0x1000 : 0)
        if keyCode == Self.tabKey {
            return Self.symbols(modifiers) + "Tab"
        }
        return Hotkey(carbonKeyCode: Int(keyCode), carbonModifiers: carbon).displayText
    }

    private static func symbols(_ modifiers: Modifiers) -> String {
        (modifiers.contains(.control) ? "⌃" : "") + (modifiers.contains(.option) ? "⌥" : "")
            + (modifiers.contains(.shift) ? "⇧" : "") + (modifiers.contains(.command) ? "⌘" : "")
    }
}
