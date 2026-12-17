import CoreGraphics
import Foundation
import Testing

@testable import SwitcherFeature

/// Pins moving the selection, typing to filter and the list changing while open.
struct SessionStateTests {
    private let entries = [
        Fixtures.window(1, pid: 10, name: "Editor", title: "main.swift"),
        Fixtures.window(2, pid: 20, name: "Browser", title: "Docs"),
        Fixtures.window(3, pid: 20, name: "Browser", title: "Mail"),
        Fixtures.window(4, pid: 30, name: "Notes", title: "List"),
    ]

    private func session(selection: Int = 1) -> SessionState {
        SessionState(
            scope: .allApps, shortcut: .appsDefault,
            list: SessionList(entries: entries, selection: selection, sourceIsFirst: true))
    }

    @Test func steppingWrapsButAHeldKeyStopsAtTheEnd() {
        var state = session(selection: 3)
        state.step(by: 1, isRepeat: true)
        #expect(state.selection == 3)
        state.step(by: 1, isRepeat: false)
        #expect(state.selection == 0)
        #expect(state.source?.windowID == 1)
    }

    @Test func typingFiltersAndKeepsTheSelectedEntryWhenItStillMatches() {
        var state = session(selection: 1)
        state.type("brow")
        #expect(state.shown.map(\.windowID) == [2, 3])
        #expect(state.selected?.windowID == 2)
        state.type("ser mail")
        #expect(state.shown.map(\.windowID) == [3])
        state.deleteBackward()
        #expect(state.query == "browser mai")
        while !state.query.isEmpty { state.deleteBackward() }
        #expect(state.shown.count == 4)
    }

    @Test func theWindowsKeyCyclesTheSelectedAppsWindows() {
        var state = session(selection: 1)
        state.cycleAppWindows(backwards: false)
        #expect(state.selected?.windowID == 3)
        state.cycleAppWindows(backwards: false)
        #expect(state.selected?.windowID == 2)
        state.select(0)
        state.cycleAppWindows(backwards: false)
        #expect(state.selected?.windowID == 1)
    }

    @Test func aFresherListKeepsTheOrderAndTheSelection() {
        var state = session(selection: 2)
        let newWindow = Fixtures.window(5, pid: 40, name: "Terminal")
        state.update(from: [entries[3], entries[2], entries[0], newWindow])
        #expect(state.shown.map(\.windowID) == [1, 3, 4, 5])
        #expect(state.selected?.windowID == 3)
        state.remove { $0.pid == 20 }
        #expect(state.shown.map(\.windowID) == [1, 4, 5])
    }

    @Test func titleMotionHoldsThenMovesAtItsSpeed() {
        #expect(ScrollingTitle.offset(elapsed: 0.2, cycle: 100) == 0)
        #expect(abs(ScrollingTitle.offset(elapsed: 1.4, cycle: 100) - 26) < 0.001)
        #expect(ScrollingTitle.offset(elapsed: 1, cycle: 0) == 0)
    }

    @Test func systemShortcutsClashOnlyOnTheSameKeysAndModifiers() {
        let command: UInt32 = 0x10_0000
        let shift: UInt32 = 0x2_0000
        let used = [SwitcherShortcut.appsDefault]
        #expect(SystemSwitcherTakeover.clashes(keyCode: 48, carbonModifiers: command, with: used))
        #expect(SystemSwitcherTakeover.clashes(keyCode: 48, carbonModifiers: command | shift, with: used))
        #expect(!SystemSwitcherTakeover.clashes(keyCode: 50, carbonModifiers: command, with: used))
        #expect(!SystemSwitcherTakeover.clashes(keyCode: 48, carbonModifiers: 0x8_0000, with: used))
    }
}
