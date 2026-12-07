import AppKit
import SwiftUI
import Testing

@testable import GaugeUI

@Suite struct DropdownTests {
    @Test func stackedPointsAccumulateAndAlignNewest() {
        let user = ChartSeries(id: "user", color: .blue, values: [0.1, 0.2, 0.3])
        let sys = ChartSeries(id: "system", color: .red, values: [0.05, 0.1])
        let pts = HistoryChart.stackedPoints([user, sys])
        let last = pts.filter { $0.index == 2 }
        #expect(last.map(\.upper) == [0.3, 0.4])  // user, then system stacked on it
        #expect(pts.filter { $0.series == "system" }.map(\.index) == [1, 2])
    }

    @Test func stackedPointsLowerIsPreviousUpper() {
        let a = ChartSeries(id: "a", color: .blue, values: [1, 2])
        let b = ChartSeries(id: "b", color: .red, values: [3, 4])
        let pts = HistoryChart.stackedPoints([a, b])
        #expect(
            pts == [
                StackedPoint(series: "a", index: 0, lower: 0, upper: 1),
                StackedPoint(series: "a", index: 1, lower: 0, upper: 2),
                StackedPoint(series: "b", index: 0, lower: 1, upper: 4),
                StackedPoint(series: "b", index: 1, lower: 2, upper: 6),
            ])
    }

    @Test func stackedPointsHandleEmptyInput() {
        #expect(HistoryChart.stackedPoints([]).isEmpty)
        #expect(HistoryChart.stackedPoints([ChartSeries(id: "a", color: .blue, values: [])]).isEmpty)
    }

    @Test func mirroredValuesNegate() { #expect(MirroredChart.mirroredValues([1, 0, 2]) == [-1, 0, -2]) }

    @Test func containerHeightCap() {
        #expect(DropdownContainer<EmptyView, EmptyView>.maxHeight(forVisibleHeight: 1000) == 920)
        #expect(DropdownContainer<EmptyView, EmptyView>.maxHeight(forVisibleHeight: 150) == 200)
    }

    @Test func shortcutTextShowsModifierGlyphsInMenuOrder() {
        #expect(MenuItemRow.shortcutText(KeyboardShortcut(",", modifiers: .command)) == "⌘,")
        #expect(MenuItemRow.shortcutText(KeyboardShortcut("q", modifiers: [.command, .option])) == "⌥⌘Q")
        #expect(
            MenuItemRow.shortcutText(KeyboardShortcut("k", modifiers: [.command, .shift, .control, .option]))
                == "⌃⌥⇧⌘K")
        #expect(MenuItemRow.shortcutText(KeyboardShortcut(.return, modifiers: [])) == "↩")
        #expect(MenuItemRow.shortcutText(KeyboardShortcut(.escape, modifiers: .command)) == "⌘⎋")
    }
}

@Suite @MainActor struct ProcessIconCacheTests {
    @Test func iconIsCachedPerPID() {
        let cache = ProcessIconCache()
        let first = cache.icon(for: 999_999)
        #expect(cache.icon(for: 999_999) === first)
        #expect(cache.count == 1)
    }

    @Test func retainDropsPIDsNotInTheLatestList() {
        let cache = ProcessIconCache()
        _ = cache.icon(for: 1)
        _ = cache.icon(for: 999_998)
        _ = cache.icon(for: 999_999)
        cache.retain(pids: [1, 999_999])
        #expect(cache.count == 2)
        cache.retain(pids: [])
        #expect(cache.count == 0)
    }
}
