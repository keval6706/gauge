import Observation

/// The Edit Hotkey sheet's draft for one hotkey name. The recorder (``HotkeyRecorder``) is
/// bound to ``draft``; the hotkey itself changes only on ``save()``, and Cancel leaves it as
/// it was. Either way `onFinish` runs once, so the caller can refresh its list.
@MainActor
@Observable
public final class HotkeyEditModel: Identifiable {
    /// The hotkey name being edited, for example "dropdown.cpu".
    public let name: String
    /// The hotkey as recorded so far; nil for none.
    public private(set) var draft: Hotkey?
    /// Whether the sheet ended (saved or cancelled); later saves and cancels do nothing.
    public private(set) var isFinished = false

    @ObservationIgnored private let saved: Hotkey?
    @ObservationIgnored private let otherNames: [String]
    @ObservationIgnored private let store: any HotkeyStoring
    @ObservationIgnored private let onFinish: @MainActor () -> Void

    /// Starts from the saved hotkey of `name`. `otherNames`
    /// are the names a recorded hotkey must not duplicate (`name` itself is skipped).
    public init(
        name: String, otherNames: [String], store: any HotkeyStoring,
        onFinish: @escaping @MainActor () -> Void = {}
    ) {
        self.name = name
        self.otherNames = otherNames
        self.store = store
        self.onFinish = onFinish
        self.saved = store.hotkey(named: name)
        self.draft = saved
    }

    /// Whether the draft differs from the saved hotkey.
    public var hasChanges: Bool { draft != saved }

    /// The other name that already uses the draft hotkey, if any.
    public var conflictingName: String? {
        guard let draft else { return nil }
        return Hotkey.owner(of: draft, among: otherNames, except: name) { [store] in store.hotkey(named: $0) }
    }

    /// Whether Save may be clicked: the draft isn't another name's hotkey.
    public var canSave: Bool { conflictingName == nil }

    /// Takes what the recorder recorded (nil when it was cleared there).
    public func record(_ hotkey: Hotkey?) {
        draft = hotkey
    }

    /// Clears the draft (and so the recorder).
    public func clear() {
        draft = nil
    }

    /// Saves the draft as the hotkey of ``name``. Does nothing while it is a duplicate.
    public func save() {
        guard canSave, !isFinished else { return }
        store.setHotkey(draft, named: name)
        finish()
    }

    /// Leaves the saved hotkey as it was. Safe to call again once the sheet ended, for
    /// example when it disappears after Save.
    public func cancel() {
        guard !isFinished else { return }
        finish()
    }

    private func finish() {
        isFinished = true
        onFinish()
    }
}
