import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import SensorsFeature

@Suite @MainActor struct SensorsTemperaturesTileTests {
    private let sensors = (1...6).map { cpuSensor(Double(50 + $0), label: "CPU Die \($0)") }

    private func renderedHeight(isShowingAll: Bool) throws -> CGFloat {
        let tile = SensorsTemperaturesTile(
            groups: sensorGroups(sensors, hidden: []), sensors: sensors, unit: .celsius, loadState: .ready,
            isShowingAll: .constant(isShowingAll)
        )
        .frame(width: 300)
        return try #require(ImageRenderer(content: tile).nsImage).size.height
    }

    /// The dropdown lays its tiles out twice (as they are, and inside a scroll view when
    /// they don't fit), so the expansion must come from the caller, not the tile's own state.
    @Test func callerBindingDecidesWhetherEverySensorIsListed() throws {
        let collapsed = try renderedHeight(isShowingAll: false)
        let expanded = try renderedHeight(isShowingAll: true)
        #expect(expanded > collapsed + CGFloat(sensors.count) * 10)
    }

    @Test func chevronPointsDownWhenExpanded() {
        #expect(SensorsTemperaturesTile.chevronDegrees(isExpanded: false) == 0)
        #expect(SensorsTemperaturesTile.chevronDegrees(isExpanded: true) == 90)
    }

    @Test func voiceOverHearsTheExpansionState() {
        #expect(SensorsTemperaturesTile.accessibilityState(isExpanded: false) == "Collapsed")
        #expect(SensorsTemperaturesTile.accessibilityState(isExpanded: true) == "Expanded")
    }

    /// The list is revealed with an animation. It collapses at once: the popover shrinks in
    /// one step, so an animated collapse would be cut off at the bottom while it runs.
    @Test func onlyExpandingAnimatesAndReduceMotionNeverDoes() {
        #expect(SensorsTemperaturesTile.listAnimation(expanding: true, reduceMotion: false) != nil)
        #expect(SensorsTemperaturesTile.listAnimation(expanding: false, reduceMotion: false) == nil)
        #expect(SensorsTemperaturesTile.listAnimation(expanding: true, reduceMotion: true) == nil)
        #expect(SensorsTemperaturesTile.chevronAnimation(reduceMotion: false) != nil)
        #expect(SensorsTemperaturesTile.chevronAnimation(reduceMotion: true) == nil)
    }
}
