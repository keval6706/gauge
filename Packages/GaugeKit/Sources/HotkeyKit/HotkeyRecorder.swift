import KeyboardShortcuts
import SwiftUI

/// The shortcut recorder of an Edit Hotkey sheet: click it, then press a shortcut.
///
/// It is the `KeyboardShortcuts` recorder bound to `model`'s draft, so recording saves and
/// registers nothing. The package beeps at a shortcut without ⌘, ⌃ or ⌥ (Shift alone
/// doesn't count; a function key such as F5 needs none), refuses one Gauge's menus use, and
/// warns, with an alert, about one macOS already uses (offering to use it anyway).
public struct HotkeyRecorder: View {
    private let model: HotkeyEditModel

    /// A recorder feeding `model`.
    public init(model: HotkeyEditModel) {
        self.model = model
    }

    /// The recorder field.
    public var body: some View {
        KeyboardShortcuts.Recorder(
            shortcut: Binding(
                get: { model.draft?.shortcut },
                set: { model.record($0.map(Hotkey.init)) }))
    }
}
