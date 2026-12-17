import Foundation

/// A key event as the switcher's key watcher sees it.
struct SwitcherKeyEvent: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case keyDown
        /// A modifier key went down or up.
        case modifiers
    }

    let kind: Kind
    let keyCode: UInt16
    let modifiers: SwitcherShortcut.Modifiers
    let isRepeat: Bool
    /// The text the key types, without Command applied.
    let characters: String
}

/// What the switcher does with a key.
enum SwitcherKeyAction: Equatable, Sendable {
    /// Not the switcher's: the key goes on to the app in front.
    case pass
    /// Opens the switcher for `scope`; `backwards` when Shift is held.
    case open(SessionScope, backwards: Bool)
    case next(isRepeat: Bool)
    case previous(isRepeat: Bool)
    case left, right, rowUp, rowDown
    /// Steps through the selected app's windows (the Windows shortcut while open).
    case cycleAppWindows(backwards: Bool)
    case commit
    case cancel
    case closeWindow
    case quitApp
    case type(String)
    case deleteBackward
    /// Swallowed with no effect, so it doesn't reach the app behind the panel.
    case ignore
}

/// The shortcuts that open the switcher.
struct SwitcherShortcuts: Equatable, Sendable {
    var apps: SwitcherShortcut
    var windows: SwitcherShortcut
    /// Nil when the All windows shortcut is off.
    var allWindows: SwitcherShortcut?
}

/// Decides what each key does.
enum SwitcherKeys {
    static let escape: UInt16 = 53
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let delete: UInt16 = 51
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
    static let downArrow: UInt16 = 125
    static let upArrow: UInt16 = 126
    /// US key positions, for layouts whose letters aren't Latin.
    static let qKey: UInt16 = 12
    static let wKey: UInt16 = 13

    /// What `event` does while the switcher is closed.
    static func whenClosed(_ event: SwitcherKeyEvent, shortcuts: SwitcherShortcuts) -> SwitcherKeyAction {
        guard event.kind == .keyDown else { return .pass }
        let candidates: [(SwitcherShortcut?, SessionScope)] = [
            (shortcuts.apps, .allApps), (shortcuts.windows, .frontApp), (shortcuts.allWindows, .allWindows),
        ]
        for case (let shortcut?, let scope) in candidates
        where shortcut.matches(keyCode: event.keyCode, held: event.modifiers) {
            let backwards = shortcut.shiftGoesBack && event.modifiers.contains(.shift)
            return .open(scope, backwards: backwards)
        }
        return .pass
    }

    /// What `event` does while the switcher, opened with `session`, is open. `queryIsEmpty`:
    /// nothing has been typed yet, so W and Q act instead of searching.
    static func whenOpen(
        _ event: SwitcherKeyEvent, session: SwitcherShortcut, shortcuts: SwitcherShortcuts, queryIsEmpty: Bool
    ) -> SwitcherKeyAction {
        if event.kind == .modifiers { return session.isHeld(event.modifiers) ? .pass : .commit }
        if let action = movement(event, session: session, shortcuts: shortcuts) { return action }
        if event.keyCode == shortcuts.windows.keyCode || isWindowsCharacter(event, shortcuts.windows) {
            return queryIsEmpty ? .cycleAppWindows(backwards: event.modifiers.contains(.shift)) : .ignore
        }
        if queryIsEmpty && !event.isRepeat {
            switch letter(event) {
            case "w": return .closeWindow
            case "q": return .quitApp
            default: break
            }
        }
        let text = event.characters
        guard !text.isEmpty, text.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else {
            return .ignore
        }
        return .type(text)
    }

    /// Keys that always do the same while open.
    private static let fixedKeys: [UInt16: SwitcherKeyAction] = [
        escape: .cancel, returnKey: .commit, enter: .commit, delete: .deleteBackward, leftArrow: .left,
        rightArrow: .right, upArrow: .rowUp, downArrow: .rowDown,
    ]

    /// Escape, Return, Delete, the arrows, and the session's (or the Apps) shortcut key, which
    /// steps forwards, or backwards with Shift.
    private static func movement(
        _ event: SwitcherKeyEvent, session: SwitcherShortcut, shortcuts: SwitcherShortcuts
    ) -> SwitcherKeyAction? {
        if let action = fixedKeys[event.keyCode] { return action }
        let stepping: SwitcherShortcut
        if event.keyCode == session.keyCode {
            stepping = session
        } else if event.keyCode == shortcuts.apps.keyCode {
            // The Apps shortcut inside a Windows session steps through its list.
            stepping = shortcuts.apps
        } else {
            return nil
        }
        let backwards = event.modifiers.contains(.shift) && stepping.shiftGoesBack
        return backwards ? .previous(isRepeat: event.isRepeat) : .next(isRepeat: event.isRepeat)
    }

    /// The Windows shortcut's key, by the character it types, so ⌘` works on other layouts.
    private static func isWindowsCharacter(_ event: SwitcherKeyEvent, _ windows: SwitcherShortcut) -> Bool {
        windows.keyCode == SwitcherShortcut.graveKey && event.characters == "`"
    }

    /// The Latin letter a key types, lowercased and without accents; for a layout with no
    /// Latin letters, the letter at that US key position.
    static func letter(_ event: SwitcherKeyEvent) -> Character? {
        let folded = event.characters.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        if folded.count == 1, let character = folded.first, character.isASCII, character.isLetter {
            return character
        }
        switch event.keyCode {
        case qKey: return "q"
        case wKey: return "w"
        default: return nil
        }
    }
}

/// Moving the selection through a grid of entries.
enum SwitcherGrid {
    /// How many columns `count` entries take when `fit` fit across: as few rows as possible,
    /// then the entries shared evenly between them (6 entries, 4 across: 3 and 3).
    static func columns(count: Int, fit: Int, limit: Int = 0) -> Int {
        guard count > 0 else { return 1 }
        var across = max(1, fit)
        if limit > 0 { across = min(across, limit) }
        let rows = Int((Double(count) / Double(across)).rounded(.up))
        return max(1, Int((Double(count) / Double(rows)).rounded(.up)))
    }

    /// The selection one step along, wrapping at either end.
    static func step(_ index: Int, by offset: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + offset) % count + count) % count
    }

    /// The selection one step along without wrapping (a held key stops at the end).
    static func clampedStep(_ index: Int, by offset: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index + offset, 0), count - 1)
    }

    /// The selection a row up or down; down onto a shorter last row lands on its last entry.
    static func row(_ index: Int, down: Bool, columns: Int, count: Int) -> Int {
        guard count > 0, columns > 0 else { return index }
        if down {
            let target = index + columns
            if target < count { return target }
            let lastRowStart = (count - 1) / columns * columns
            return index < lastRowStart ? count - 1 : index
        }
        return index - columns >= 0 ? index - columns : index
    }
}
