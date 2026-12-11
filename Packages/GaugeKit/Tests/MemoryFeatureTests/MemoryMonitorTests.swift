import Foundation
import GaugeCore
import GaugeUI
import Testing

@testable import MemoryFeature

/// Polls `condition` on the main actor until it holds or `timeout` passes.
@MainActor private func waitUntil(
    timeout: Duration = .seconds(10), _ condition: @MainActor () -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

@Suite @MainActor final class MemoryMonitorTests {
    /// Suites handed out by this test's helpers; cleared when the test's suite instance goes away.
    private var suiteNames: [String] = []

    isolated deinit {
        for name in suiteNames { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
    }

    private func preferences(topProcessCount: Int, _ test: String = #function) throws -> MemoryPreferences {
        let (defaults, name) = try testDefaults(test)
        suiteNames.append(name)
        let preferences = MemoryPreferences(defaults: defaults)
        preferences.topProcessCount = topProcessCount
        return preferences
    }

    @Test func contributesOneMemoryItemInEveryStyle() throws {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([]))
        #expect(MemoryMonitor.id == "memory")
        #expect(MemoryMonitor.symbolName == "gauge.memory")
        // Resolved from the module's string catalog, not the app's.
        #expect(String(localized: MemoryMonitor.displayName) == "Memory")
        #expect(monitor.menuBarItems.map(\.id) == ["memory", "memory.pages", "memory.usedFree"])
        let item = try #require(monitor.menuBarItems.first)
        #expect(item.supportedStyles == MenuBarStyle.allCases)
        #expect(item.warningRule == .onOff(defaultEnabled: true))
        #expect(item.defaultEnabled)
        let switchTitle = try #require(item.warningSwitchTitle)
        #expect(String(localized: switchTitle) == "Highlight when memory pressure is high")
        #expect(String(localized: item.summary) == "Memory in use. Turns red when memory pressure is high.")
        #expect(monitor.isAvailable)
    }

    @Test func menuBarReadingIsUnavailableUntilFirstSample() throws {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([]))
        let reading = try #require(monitor.menuBarItems.first).reading()
        #expect(reading.valueText == nil)
        #expect(reading.warningValue == nil)
    }

    @Test func menuBarReadingShowsUsedPercent() async throws {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([.success(memorySnapshot(at: 0))]))
        await monitor.model.sample()
        let reading = try #require(monitor.menuBarItems.first).reading()
        #expect(reading.valueText == Formatters.percent(0.4375))
        #expect(reading.reservedValueTexts == [Formatters.percent(1)])
        #expect(reading.fraction == 0.4375)
        #expect(reading.history == [0.4375])
        #expect(reading.historyRange == 0...1)
    }

    /// After a pause the page rates are measured afresh, not over the pause.
    @Test func resetBaselineDropsThePageBaseline() async {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([.success(memorySnapshot(at: 0))]))
        await monitor.model.sample()
        #expect(monitor.model.hasBaseline)
        monitor.resetBaseline()
        #expect(!monitor.model.hasBaseline)
        #expect(monitor.model.usage != nil)
    }

    @Test func warningTriggersOnlyAtCriticalPressure() async throws {
        var triggered: [Bool] = []
        for pressure: MemoryPressure? in [.normal, .warning, .critical, nil] {
            let monitor = MemoryMonitor(reader: FakeMemoryReader([.success(memorySnapshot(pressure: pressure, at: 0))]))
            await monitor.model.sample()
            let item = try #require(monitor.menuBarItems.first)
            let rule = try #require(item.warningRule)
            triggered.append(
                rule.isTriggered(value: item.reading().warningValue, threshold: rule.defaultThreshold, enabled: true))
        }
        #expect(triggered == [false, false, true, false])
    }

    @Test func warningValueIsNilWhenUnavailable() async throws {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([.success(memorySnapshot(pressure: .critical, at: 0))]))
        for _ in 0...MemoryModel.failuresUntilUnavailable {
            await monitor.model.sample()
        }
        #expect(monitor.model.status == .unavailable)
        #expect(MemoryMonitor.menuBarReading(monitor.model).warningValue == nil)
    }

    @Test func detailVisibilityTogglesProcessSampling() throws {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([]), preferences: try preferences(topProcessCount: 5))
        #expect(monitor.model.includeProcesses == false)
        monitor.detailDidOpen()
        #expect(monitor.model.includeProcesses == true)
        monitor.detailDidClose()
        #expect(monitor.model.includeProcesses == false)
    }

    @Test func zeroTopProcessesNeverSamplesProcesses() async throws {
        let reader = FakeMemoryReader([])
        let monitor = MemoryMonitor(reader: reader, preferences: try preferences(topProcessCount: 0))
        monitor.detailDidOpen()
        #expect(monitor.model.includeProcesses == false)
        #expect(await waitUntil { reader.readCount >= 1 })
        #expect(reader.includeProcessesRequests.allSatisfy { !$0 })
        monitor.detailDidClose()
    }

    @Test func raisingTheProcessCountWhileOpenSamplesNow() async throws {
        let reader = FakeMemoryReader([])
        let preferences = try preferences(topProcessCount: 0)
        let monitor = MemoryMonitor(reader: reader, preferences: preferences)
        monitor.detailDidOpen()
        #expect(await waitUntil { reader.readCount == 1 })

        preferences.topProcessCount = 3
        #expect(await waitUntil { reader.includeProcessesRequests == [false, true] })
        #expect(monitor.model.processLimit == 3)
        preferences.topProcessCount = 10
        #expect(await waitUntil { reader.readCount == 3 })
        monitor.detailDidClose()
    }

    @Test func menuItemsOpenActivityMonitor() throws {
        let monitor = MemoryMonitor(reader: FakeMemoryReader([]), preferences: try preferences(topProcessCount: 5))
        #expect(monitor.menuItems.map(\.id) == ["activityMonitor"])
        #expect(monitor.menuItems.map { String(localized: $0.title) } == ["Open Activity Monitor…"])
        #expect(monitor.settingsView != nil)
    }
}
