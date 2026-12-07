import GaugeCore
import Testing

@testable import BatteryFeature

@Suite @MainActor struct BatteryDetailViewTests {
    private func view(_ model: BatteryModel) -> BatteryDetailView {
        BatteryDetailView(model: model, temperatureUnit: { .celsius })
    }

    @Test func legendIsEmptyWhileLoading() {
        let view = view(BatteryModel(reader: FakeBatteryReader([])))
        #expect(view.legendValue == "")
        #expect(view.isGraphAvailable)
    }

    @Test func legendShowsTheChargePercent() async {
        let model = BatteryModel(reader: FakeBatteryReader([.success(batterySnapshot(charge: 0.8))]))
        await model.sample()
        #expect(view(model).legendValue == Formatters.percent(0.8))
        #expect(view(model).isGraphAvailable)
    }

    @Test func legendShowsADashWhenUnavailable() async {
        let model = BatteryModel(reader: FakeBatteryReader([.failure(ReadFailure())]))
        await model.sample()
        #expect(view(model).legendValue == "—")
        #expect(!view(model).isGraphAvailable)
    }
}
