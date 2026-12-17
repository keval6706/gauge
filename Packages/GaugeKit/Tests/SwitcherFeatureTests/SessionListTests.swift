import CoreGraphics
import Foundation
import Testing

@testable import SwitcherFeature

/// Pins which entries a session lists, in what order, and which is selected first.
struct SessionListTests {
    private let editor = Fixtures.window(1, pid: 10, name: "Editor")
    private let browser = Fixtures.window(2, pid: 20, name: "Browser")
    private let browserTwo = Fixtures.window(3, pid: 20, name: "Browser", title: "Docs")
    private let notes = Fixtures.window(4, pid: 30, name: "Notes", minimized: true)
    private let finder = Fixtures.appEntry(40, "Finder", bundleID: "com.apple.finder")
    private let music = Fixtures.appEntry(50, "Music")

    private func history(_ windows: [CGWindowID]) -> UseHistory {
        var history = UseHistory()
        for window in windows.reversed() { history.recordFocus(window: window, pid: 0) }
        return history
    }

    private func make(
        _ entries: [SwitcherWindow], scope: SessionScope = .allApps, options: SessionOptions = SessionOptions(),
        history: UseHistory = UseHistory(), source: SessionSource, backwards: Bool = false
    ) -> SessionList {
        SessionList.make(
            from: entries, request: SessionRequest(scope: scope, source: source, backwards: backwards),
            options: options, history: history, frontToBack: [])
    }

    @Test func theCurrentWindowIsFirstAndTheLastOneUsedIsSelected() {
        let list = make(
            [browser, editor, browserTwo], history: history([1, 2, 3]), source: SessionSource(pid: 10, windowID: 1))
        #expect(list.entries.map(\.windowID) == [1, 2, 3])
        #expect(list.selection == 1)
        #expect(list.sourceIsFirst)
    }

    @Test func shiftHeldSelectsTheLastEntry() {
        let list = make(
            [editor, browser, browserTwo], history: history([1, 2, 3]), source: SessionSource(pid: 10, windowID: 1),
            backwards: true)
        #expect(list.selection == 2)
    }

    @Test func withNoCurrentWindowAnotherAppIsSelected() {
        let list = make([editor, browser], history: history([1, 2]), source: SessionSource(pid: 10, windowID: nil))
        #expect(list.entries.first?.windowID == 1)
        #expect(list.selection == 1)
        let fromDesktop = make(
            [editor, browser], history: history([1, 2]), source: SessionSource(pid: 99, windowID: nil))
        #expect(fromDesktop.selection == 0)
        #expect(!fromDesktop.sourceIsFirst)
    }

    @Test func onlyFinderIsListedWithoutAWindowByDefault() {
        let all = [editor, finder, music]
        let list = make(all, source: SessionSource(pid: 10, windowID: 1))
        #expect(list.entries.map(\.appName) == ["Editor", "Finder"])
        var everyApp = SessionOptions()
        everyApp.windowlessApps = .all
        #expect(make(all, options: everyApp, source: SessionSource(pid: 10, windowID: 1)).entries.count == 3)
    }

    @Test func appRulesOverrideTheWindowlessChoice() {
        var options = SessionOptions()
        options.windowlessApps = .none
        options.appRules = ["test.Music": .showWithoutWindows, "test.Editor": .never]
        let list = make([editor, browser, music], options: options, source: SessionSource(pid: 20, windowID: 2))
        #expect(list.entries.map(\.appName) == ["Browser", "Music"])
    }

    @Test func theWindowsShortcutListsOnlyTheFrontApp() {
        let list = make(
            [editor, browser, browserTwo, finder], scope: .frontApp, history: history([2, 3]),
            source: SessionSource(pid: 20, windowID: 2))
        #expect(list.entries.map(\.windowID) == [2, 3])
    }

    @Test func theWindowsShortcutOpensForAnAppWithNoWindow() {
        let list = make([editor, music], scope: .frontApp, source: SessionSource(pid: 50, windowID: nil))
        #expect(list.entries.map(\.appName) == ["Music"])
    }

    @Test func allWindowsLeavesOutAppEntries() {
        let list = make([editor, finder], scope: .allWindows, source: SessionSource(pid: 10, windowID: 1))
        #expect(list.entries.map(\.appName) == ["Editor"])
    }

    @Test func minimizedWindowsCanGoLastOrBeHidden() {
        var options = SessionOptions()
        options.minimizedPlacement = .end
        let all = [notes, editor, browser]
        let source = SessionSource(pid: 10, windowID: 1)
        let atEnd = make(all, options: options, history: history([4, 1, 2]), source: source)
        #expect(atEnd.entries.map(\.windowID) == [1, 2, 4])
        options.minimizedPlacement = .hidden
        let hidden = make(all, options: options, history: history([4, 1, 2]), source: source)
        #expect(hidden.entries.map(\.windowID) == [1, 2])
    }

    @Test func thisDesktopOnlyStillShowsFullscreenWindows() {
        let parked = Fixtures.window(5, pid: 60, otherSpace: true)
        let fullscreen = Fixtures.window(6, pid: 70, fullscreen: true, otherSpace: true)
        var options = SessionOptions()
        options.currentDesktopOnly = true
        let list = make([editor, parked, fullscreen], options: options, source: SessionSource(pid: 10, windowID: 1))
        #expect(list.entries.map(\.windowID) == [1, 6])
    }

    @Test func oneEntryPerAppPrefersAShowingWindow() {
        let parked = Fixtures.window(7, pid: 20, name: "Browser", otherSpace: true)
        var options = SessionOptions()
        options.oneEntryPerApp = true
        let list = make(
            [parked, browser, editor], options: options, history: history([1, 7, 2]),
            source: SessionSource(pid: 10, windowID: 1))
        #expect(list.entries.map(\.windowID) == [1, 2])
    }

    @Test func theCapKeepsOneEntryForEveryAppAndTheOrder() {
        var entries = (1...60).map { Fixtures.window(CGWindowID($0), pid: 1) }
        entries.append(Fixtures.window(100, pid: 2))
        let capped = SessionList.capped(entries)
        #expect(capped.count == 48)
        #expect(capped.contains { $0.pid == 2 })
        #expect(capped.first?.windowID == 1)
        #expect(capped.last?.windowID == 100)
    }

    @Test func aWindowIsOnTheDisplayHoldingMostOfIt() {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 800)
        #expect(SessionList.isMostly(CGRect(x: 600, y: 0, width: 600, height: 400), on: display))
        #expect(!SessionList.isMostly(CGRect(x: 900, y: 0, width: 600, height: 400), on: display))
    }
}
