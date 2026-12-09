import KeyboardShortcuts

/// Where hotkeys are kept, by name, behind a protocol so tests can keep them in memory.
@MainActor
public protocol HotkeyStoring: AnyObject {
    /// The hotkey saved for `name`, or nil.
    func hotkey(named name: String) -> Hotkey?
    /// Saves `hotkey` for `name`; nil removes it.
    func setHotkey(_ hotkey: Hotkey?, named name: String)
}

/// The live hotkeys, through the `KeyboardShortcuts` package: it stores each in the
/// standard user defaults (as `KeyboardShortcuts_<name>`) and registers those with an
/// action with the system (Carbon `RegisterEventHotKey`, which needs no Accessibility
/// permission), again whenever one changes.
@MainActor
public final class HotkeyCenter: HotkeyStoring {
    /// The app's one center: the package's registrations are process-wide.
    public static let shared = HotkeyCenter()

    private init() {}

    /// The hotkey saved for `name`, or nil.
    public func hotkey(named name: String) -> Hotkey? {
        KeyboardShortcuts.getShortcut(for: KeyboardShortcuts.Name(name)).map(Hotkey.init)
    }

    /// Saves `hotkey` for `name` (registering it if it has an action); nil removes it.
    public func setHotkey(_ hotkey: Hotkey?, named name: String) {
        KeyboardShortcuts.setShortcut(hotkey?.shortcut, for: KeyboardShortcuts.Name(name))
    }

    /// Runs `actions[name]` whenever the hotkey of `name` is pressed, in any app, replacing
    /// the actions set before. A name without a hotkey is registered once it gets one.
    public func setActions(_ actions: [String: @MainActor () -> Void]) {
        KeyboardShortcuts.removeAllHandlers()
        for (name, action) in actions {
            KeyboardShortcuts.onKeyDown(for: KeyboardShortcuts.Name(name), action: action)
        }
    }
}
