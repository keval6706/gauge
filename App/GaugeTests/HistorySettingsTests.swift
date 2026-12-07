import Foundation
import GaugeCore
import GaugeUI
import HistoryKit
import Testing

@testable import Gauge

/// Pins the History settings: "Keep history" persists and reaches the recorder, Clear History
/// clears the store, and a change made before the recorder is ready isn't lost.
///
/// Serialized because every test shares one stable defaults suite (a UUID suite would leave a
/// new file in ~/Library/Preferences on every run). Each test clears it in `init` and `deinit`.
@MainActor
@Suite(.serialized)
final class HistorySettingsTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore
    private let model: SettingsModel
    private let store = CountingHistoryStore()

    init() {
        defaults = UserDefaults(suiteName: Self.suiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
        let sampler = Sampler()
        model = SettingsModel(
            features: [], settings: settings, sampler: sampler,
            controller: StatusBarController(features: [], settings: settings, sampler: sampler))
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.HistorySettingsTests"

    private func makeRecorder(store: (any HistoryStoring)?) -> HistoryRecorder {
        HistoryRecorder(sources: [], store: store, isEnabled: settings.keepsHistory)
    }

    @Test func keepsHistoryStartsFromTheStore() {
        #expect(model.keepsHistory)
    }

    @Test func historyIsUnavailableUntilARecorderIsAttached() {
        #expect(!model.isHistoryAvailable)
        model.attachHistoryRecorder(makeRecorder(store: store))
        #expect(model.isHistoryAvailable)
    }

    @Test func recorderWithoutAStoreLeavesHistoryUnavailable() {
        model.attachHistoryRecorder(makeRecorder(store: nil))
        #expect(!model.isHistoryAvailable)
    }

    @Test func turningHistoryOffPersistsAndClearsTheRecorder() async {
        let recorder = makeRecorder(store: store)
        model.attachHistoryRecorder(recorder)

        model.keepsHistory = false
        await model.historyWork?.value

        #expect(!settings.keepsHistory)
        #expect(!recorder.isEnabled)
        #expect(await store.clearCount == 1)
    }

    @Test func turningHistoryBackOnReenablesTheRecorder() async {
        let recorder = makeRecorder(store: store)
        model.attachHistoryRecorder(recorder)

        model.keepsHistory = false
        model.keepsHistory = true
        await model.historyWork?.value

        #expect(settings.keepsHistory)
        #expect(recorder.isEnabled)
    }

    @Test func clearHistoryClearsTheStore() async {
        model.attachHistoryRecorder(makeRecorder(store: store))

        model.clearHistory()
        await model.historyWork?.value

        #expect(await store.clearCount == 1)
    }

    @Test func turningHistoryOffBeforeTheRecorderIsReadyClearsOnceItIs() async {
        model.keepsHistory = false
        let recorder = makeRecorder(store: store)
        model.attachHistoryRecorder(recorder)
        await model.historyWork?.value

        #expect(!recorder.isEnabled)
        #expect(await store.clearCount == 1)
    }

    @Test func historyLeftOnAtLaunchIsNotCleared() async {
        model.attachHistoryRecorder(makeRecorder(store: store))
        await model.historyWork?.value

        #expect(await store.clearCount == 0)
    }
}

/// Pins the quit flow's timeout: Gauge quits even when the final flush hangs.
@MainActor
struct RunWithTimeoutTests {
    @Test func finishedOperationReportsTrue() async {
        var ran = false
        let finished = await runWithTimeout(.seconds(2)) { ran = true }
        #expect(finished)
        #expect(ran)
    }

    @Test func hungOperationGivesUpAfterTheTimeout() async {
        let start = ContinuousClock.now
        // An unstructured task ignores the caller's cancellation, like a flush in flight.
        let finished = await runWithTimeout(.milliseconds(100)) {
            await Task { try? await Task.sleep(for: .seconds(5)) }.value
        }
        #expect(!finished)
        #expect(ContinuousClock.now - start < .seconds(2))
    }
}

/// A store that counts `clear` calls and keeps nothing.
private actor CountingHistoryStore: HistoryStoring {
    private(set) var clearCount = 0

    func write(_ buckets: [SeriesBucket], flushedThrough: Int64, now: Int64) {}
    func points(seriesKeys: [String], range: HistoryRange, from start: Int64, to end: Int64)
        -> [String: [HistoryPoint]]
    { [:] }
    func purge(after now: Int64) {}
    func lastWriteTime() -> Int64? { nil }
    func clear() { clearCount += 1 }
}
