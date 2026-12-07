import AppKit
import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import SensorsFeature

@Suite @MainActor struct SensorsDetailViewTests {
    private let locale = Locale(identifier: "en_US")

    private func makePreferences() throws -> SensorsPreferences {
        SensorsPreferences(defaults: try #require(UserDefaults(suiteName: "test.sensors.\(UUID())")))
    }

    @Test func tilesAreHistoryTemperaturesThenFans() {
        #expect(SensorsDetailView.visibleTiles(fanCount: 2, showFans: true) == [.history, .temperatures, .fans])
        #expect(SensorsDetailView.visibleTiles(fanCount: 0, showFans: true) == [.history, .temperatures])
        #expect(SensorsDetailView.visibleTiles(fanCount: 2, showFans: false) == [.history, .temperatures])
    }

    @Test func contextNamesTheHottestSensor() {
        #expect(SensorsDetailView.context(hottest: cpuSensor(60, label: "CPU Die 4")) == "Hottest: CPU Die 4")
        #expect(SensorsDetailView.context(hottest: nil) == nil)
    }

    @Test func showAllTitleCountsSensors() {
        #expect(SensorsDetailView.showAllTitle(count: 23) == "Show all 23 sensors")
    }

    @Test func fanRangeTextShowsMinAndMax() {
        #expect(SensorsFansTile.rangeText(fan(0, rpm: 2000), locale: locale) == "1,350 rpm – 5,777 rpm")
    }

    @Test func detailViewRendersWithFakeData() async throws {
        let sensors = [cpuSensor(52), cpuSensor(55, label: "CPU Die 2")]
        let normal = SensorsModel(
            reader: FakeSensorReader([.success(snapshot(sensors: sensors, fans: [fan(0, rpm: 2000)], at: 0))]))
        await normal.sample()
        let unavailable = SensorsModel(reader: FakeSensorReader([.failure(ReadFailure())]))
        await unavailable.sample()
        let loading = SensorsModel(reader: FakeSensorReader())
        for model in [normal, unavailable, loading] {
            let view = SensorsDetailView(model: model, preferences: try makePreferences(), unit: .celsius)
            #expect(ImageRenderer(content: view).nsImage != nil)
        }
    }

    @Test func settingsRowsRender() throws {
        let view = SensorsSettingsView(preferences: try makePreferences())
        #expect(ImageRenderer(content: VStack { view }).nsImage != nil)
    }

    @Test func monitorProvidesDetailAndSettingsViews() throws {
        let monitor = SensorsMonitor(
            reader: FakeSensorReader(), preferences: try makePreferences(), temperatureUnit: { .celsius })
        #expect(monitor.settingsView != nil)
        #expect(ImageRenderer(content: monitor.detailView).nsImage != nil)
    }
}
