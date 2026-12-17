import GaugeCore
import Testing

@testable import BatteryFeature

@Suite @MainActor struct BatteryModelTests {
    @Test func startsStaleWithNoData() {
        let model = BatteryModel(reader: FakeBatteryReader([]))
        #expect(model.status == .stale)
        #expect(model.snapshot == nil)
        #expect(model.history.count == 0)
    }

    @Test func firstSuccessfulSampleIsImmediatelyReady() async {
        let model = BatteryModel(reader: FakeBatteryReader([.success(batterySnapshot(charge: 0.8))]))
        await model.sample()
        #expect(model.snapshot != nil)
        #expect(model.history.last == 0.8)
        #expect(model.status == .ok)
    }

    @Test func overlappingSamplesRunOneAfterTheOther() async {
        let model = BatteryModel(
            reader: FakeBatteryReader([
                .success(batterySnapshot(charge: 0.8)), .success(batterySnapshot(charge: 0.6)),
            ]))
        async let first: Void = model.sample()
        async let second: Void = model.sample()
        _ = await (first, second)
        #expect(model.history.elements == [0.8, 0.6])
        #expect(model.snapshot?.charge == 0.6)
    }

    @Test func readerFailureMarksStaleThenUnavailable() async {
        let good = batterySnapshot(charge: 0.8)
        let model = BatteryModel(
            reader: FakeBatteryReader([
                .success(good), .failure(ReadFailure()), .failure(ReadFailure()), .failure(ReadFailure()),
            ]))
        await model.sample()
        await model.sample()
        #expect(model.status == .stale)
        #expect(model.displayedSnapshot == good)

        await model.sample()
        #expect(model.status == .stale)
        await model.sample()
        #expect(model.status == .unavailable)
        #expect(model.displayedSnapshot == nil)
    }

    @Test func firstReadFailingIsUnavailable() async {
        let model = BatteryModel(reader: FakeBatteryReader([.failure(ReadFailure())]))
        await model.sample()
        #expect(model.status == .unavailable)
        #expect(model.displayedSnapshot == nil)
    }

    @Test func successAfterFailuresRecovers() async {
        let model = BatteryModel(
            reader: FakeBatteryReader([.failure(ReadFailure()), .success(batterySnapshot(charge: 0.5))]))
        await model.sample()
        await model.sample()
        #expect(model.status == .ok)
        #expect(model.displayedSnapshot?.charge == 0.5)
    }

    @Test func historyKeepsCapacity() async {
        let results = (0..<5).map {
            Result<BatterySnapshot, any Error>.success(batterySnapshot(charge: Double($0) / 10))
        }
        let model = BatteryModel(reader: FakeBatteryReader(results), historyCapacity: 3)
        for _ in results { await model.sample() }
        #expect(model.history.count == 3)
        #expect(model.history.elements == [0.2, 0.3, 0.4])
    }
}
