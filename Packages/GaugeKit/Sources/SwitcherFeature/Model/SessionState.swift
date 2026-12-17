import CoreGraphics
import Foundation

/// One opening of the switcher: its entries, what has been typed and which entry is selected.
struct SessionState: Equatable, Sendable {
    let scope: SessionScope
    let shortcut: SwitcherShortcut
    /// Every entry of the session, in order.
    private(set) var entries: [SwitcherWindow]
    /// The window in front when the session opened.
    let source: SwitcherWindow?
    private(set) var query = ""
    /// The indexes of `entries` that match the query, in order.
    private(set) var visible: [Int]
    /// The selected position in `visible`.
    private(set) var selection: Int
    /// Entries being closed or quit, by id, drawn dimmed until they're gone.
    var closing: Set<String> = []

    init(scope: SessionScope, shortcut: SwitcherShortcut, list: SessionList) {
        self.scope = scope
        self.shortcut = shortcut
        entries = list.entries
        visible = Array(list.entries.indices)
        selection = list.selection
        source = list.sourceIsFirst ? list.entries.first : nil
    }

    /// The entries shown, in order.
    var shown: [SwitcherWindow] { visible.map { entries[$0] } }

    var selected: SwitcherWindow? {
        visible.indices.contains(selection) ? entries[visible[selection]] : nil
    }

    // MARK: - Moving the selection

    /// One step forward or back. A held key stops at the end; a fresh press wraps.
    mutating func step(by offset: Int, isRepeat: Bool) {
        selection =
            isRepeat
            ? SwitcherGrid.clampedStep(selection, by: offset, count: visible.count)
            : SwitcherGrid.step(selection, by: offset, count: visible.count)
    }

    /// A row up or down in a grid `columns` wide.
    mutating func row(down: Bool, columns: Int) {
        selection = SwitcherGrid.row(selection, down: down, columns: columns, count: visible.count)
    }

    /// Selects the shown entry at `position`.
    mutating func select(_ position: Int) {
        if visible.indices.contains(position) { selection = position }
    }

    /// Selects the shown entry with `id`.
    mutating func select(id: String) {
        if let position = visible.firstIndex(where: { entries[$0].id == id }) { selection = position }
    }

    /// The next or previous window of the selected entry's app, wrapping.
    mutating func cycleAppWindows(backwards: Bool) {
        guard let current = selected else { return }
        let siblings = visible.indices.filter { entries[visible[$0]].pid == current.pid }
        guard siblings.count > 1, let here = siblings.firstIndex(of: selection) else { return }
        selection = siblings[SwitcherGrid.step(here, by: backwards ? -1 : 1, count: siblings.count)]
    }

    // MARK: - Typing

    mutating func type(_ text: String) {
        setQuery(SwitcherSearch.appending(text, to: query))
    }

    mutating func deleteBackward() {
        guard !query.isEmpty else { return }
        setQuery(String(query.dropLast()))
    }

    /// Filters the entries; the selected entry stays selected while it still matches.
    private mutating func setQuery(_ newQuery: String) {
        let previous = selected?.id
        query = newQuery
        visible = SwitcherSearch.matches(newQuery, in: entries)
        if let previous, let position = visible.firstIndex(where: { entries[$0].id == previous }) {
            selection = position
        } else {
            selection = min(selection, max(visible.count - 1, 0))
        }
    }

    // MARK: - Entries changing

    /// Takes in a fresher list, keeping the selection on the same entry and the order the
    /// session opened with; new entries go at the end.
    mutating func update(from fresh: [SwitcherWindow]) {
        let previous = selected?.id
        let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var merged = entries.compactMap { byID[$0.id] }
        let known = Set(merged.map(\.id))
        merged += fresh.filter { !known.contains($0.id) && !closing.contains($0.id) }
        entries = merged
        visible = SwitcherSearch.matches(query, in: entries)
        if let previous, let position = visible.firstIndex(where: { entries[$0].id == previous }) {
            selection = position
        } else {
            selection = min(selection, max(visible.count - 1, 0))
        }
    }

    /// Removes the entries matching `remove`.
    mutating func remove(where remove: (SwitcherWindow) -> Bool) {
        update(from: entries.filter { !remove($0) })
    }
}
