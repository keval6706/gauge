import Foundation
import Testing

@testable import SwitcherFeature

/// Pins what each key does with the switcher closed and open.
struct SwitcherKeysTests {
    private let shortcuts = Fixtures.shortcuts

    private func open(_ event: SwitcherKeyEvent, queryIsEmpty: Bool = true) -> SwitcherKeyAction {
        SwitcherKeys.whenOpen(event, session: .appsDefault, shortcuts: shortcuts, queryIsEmpty: queryIsEmpty)
    }

    @Test func theShortcutsOpenTheirScopes() {
        #expect(SwitcherKeys.whenClosed(Fixtures.key(48), shortcuts: shortcuts) == .open(.allApps, backwards: false))
        #expect(
            SwitcherKeys.whenClosed(Fixtures.key(48, [.command, .shift]), shortcuts: shortcuts)
                == .open(.allApps, backwards: true))
        #expect(SwitcherKeys.whenClosed(Fixtures.key(50), shortcuts: shortcuts) == .open(.frontApp, backwards: false))
        #expect(SwitcherKeys.whenClosed(Fixtures.key(48, .option), shortcuts: shortcuts) == .pass)
        var withAll = shortcuts
        withAll.allWindows = .allWindowsDefault
        #expect(
            SwitcherKeys.whenClosed(Fixtures.key(48, .option), shortcuts: withAll)
                == .open(.allWindows, backwards: false)
        )
        #expect(SwitcherKeys.whenClosed(Fixtures.key(48, [.command, .option]), shortcuts: shortcuts) == .pass)
    }

    @Test func releasingTheModifierSwitches() {
        let released = SwitcherKeyEvent(kind: .modifiers, keyCode: 55, modifiers: [], isRepeat: false, characters: "")
        #expect(open(released) == .commit)
        let shiftDown = SwitcherKeyEvent(
            kind: .modifiers, keyCode: 56, modifiers: [.command, .shift], isRepeat: false, characters: "")
        #expect(open(shiftDown) == .pass)
    }

    @Test func tabMovesAndShiftTabGoesBack() {
        #expect(open(Fixtures.key(48)) == .next(isRepeat: false))
        #expect(open(Fixtures.key(48, isRepeat: true)) == .next(isRepeat: true))
        #expect(open(Fixtures.key(48, [.command, .shift])) == .previous(isRepeat: false))
        #expect(open(Fixtures.key(SwitcherKeys.leftArrow)) == .left)
        #expect(open(Fixtures.key(SwitcherKeys.downArrow)) == .rowDown)
    }

    @Test func returnEscapeAndTheWindowsKey() {
        #expect(open(Fixtures.key(SwitcherKeys.returnKey)) == .commit)
        #expect(open(Fixtures.key(SwitcherKeys.escape)) == .cancel)
        #expect(open(Fixtures.key(50, characters: "`")) == .cycleAppWindows(backwards: false))
        #expect(open(Fixtures.key(50, [.command, .shift], characters: "~")) == .cycleAppWindows(backwards: true))
    }

    @Test func wAndQActOnlyBeforeTyping() {
        #expect(open(Fixtures.key(13, characters: "w")) == .closeWindow)
        #expect(open(Fixtures.key(12, characters: "q")) == .quitApp)
        #expect(open(Fixtures.key(12, characters: "q", isRepeat: true)) == .type("q"))
        #expect(open(Fixtures.key(13, characters: "w"), queryIsEmpty: false) == .type("w"))
        #expect(open(Fixtures.key(14, characters: "e")) == .type("e"))
        #expect(open(Fixtures.key(SwitcherKeys.delete)) == .deleteBackward)
    }

    @Test func lettersAreReadFromTheLayout() {
        // AZERTY: the key at the US Q position types "a"; the one typing "q" counts.
        #expect(SwitcherKeys.letter(Fixtures.key(12, characters: "a")) == "a")
        #expect(SwitcherKeys.letter(Fixtures.key(0, characters: "Q")) == "q")
        // A Cyrillic layout falls back to the US positions.
        #expect(SwitcherKeys.letter(Fixtures.key(12, characters: "й")) == "q")
    }

    @Test func shortcutsWithShiftDontGoBackWithShift() {
        let shifted = SwitcherShortcut(keyCode: 48, modifiers: [.command, .shift])
        #expect(!shifted.shiftGoesBack)
        #expect(shifted.matches(keyCode: 48, held: [.command, .shift]))
        #expect(!SwitcherShortcut.appsDefault.matches(keyCode: 48, held: [.command, .control]))
    }

    @Test func gridColumnsBalanceTheRows() {
        #expect(SwitcherGrid.columns(count: 4, fit: 3) == 2)
        #expect(SwitcherGrid.columns(count: 6, fit: 4) == 3)
        #expect(SwitcherGrid.columns(count: 7, fit: 4) == 4)
        #expect(SwitcherGrid.columns(count: 12, fit: 8, limit: 4) == 4)
        #expect(SwitcherGrid.columns(count: 2, fit: 6) == 2)
    }

    @Test func gridMovesWrapSidewaysButNotDownwards() {
        #expect(SwitcherGrid.step(3, by: 1, count: 4) == 0)
        #expect(SwitcherGrid.step(0, by: -1, count: 4) == 3)
        #expect(SwitcherGrid.clampedStep(3, by: 1, count: 4) == 3)
        #expect(SwitcherGrid.row(1, down: true, columns: 4, count: 6) == 5)
        #expect(SwitcherGrid.row(2, down: true, columns: 4, count: 6) == 5)
        #expect(SwitcherGrid.row(5, down: true, columns: 4, count: 6) == 5)
        #expect(SwitcherGrid.row(5, down: false, columns: 4, count: 6) == 1)
    }

    @Test func searchMatchesEveryWordIgnoringCaseAndAccents() {
        let entries = [
            Fixtures.window(1, pid: 1, name: "Safari", title: "Café menu"),
            Fixtures.window(2, pid: 2, name: "Mail", title: "Inbox"),
        ]
        #expect(SwitcherSearch.matches("cafe", in: entries) == [0])
        #expect(SwitcherSearch.matches("SAF menu", in: entries) == [0])
        #expect(SwitcherSearch.matches("", in: entries) == [0, 1])
        #expect(SwitcherSearch.matches("inbox safari", in: entries).isEmpty)
        #expect(SwitcherSearch.appending("a\u{7}\nb", to: "") == "ab")
        #expect(SwitcherSearch.appending(String(repeating: "x", count: 70), to: "").count == 64)
    }
}
