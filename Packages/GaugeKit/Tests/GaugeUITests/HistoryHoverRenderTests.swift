import AppKit
import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// The hover label with many series (Sensors, Fans) on the smallest chart. Set
/// GAUGE_HISTORY_RENDER_DIR to also write history-hover-five-lines.png there.
@Suite @MainActor struct HistoryHoverRenderTests {
    @Test func annotationIsCappedToThePlotMinusItsInsets() {
        #expect(HistoryHoverLayer.annotationMaxHeight(plotHeight: 100) == 92)
        #expect(HistoryHoverLayer.annotationMaxHeight(plotHeight: 4) == 0)
    }

    @Test func fiveLinesAtMinimumHeightRenderWithHoverPinned() throws {
        let now = Date.now
        let colors: [Color] = [.blue, .purple, .teal, .cyan, .mint]
        let lines = colors.indices.map {
            HistoryLine(seriesKey: "s\($0)", label: "Sensor \($0 + 1)", color: colors[$0])
        }
        let spec = HistoryChartSpec(
            id: "sensors", title: "Sensors", layout: .lines(lines), scale: .peak(floor: 100), format: { "\(Int($0))°" })
        let end = HistoryRange.day.bucketStart(Int64(now.timeIntervalSince1970))
        let points = Dictionary(
            uniqueKeysWithValues: lines.indices.map { index in
                (
                    "s\(index)",
                    (0..<1_440).map { step in
                        let value = 40 + Double(index * 8) + 10 * sin(Double(step) / 90)
                        return HistoryPoint(
                            time: end - Int64(1_439 - step) * 60, min: value - 3, average: value, max: value + 3,
                            count: 1)
                    }
                )
            })
        let view = HistoryChartView(
            model: HistoryChartModel(spec: spec, range: .day, points: points), now: now,
            hoverTime: end - 6 * 3_600
        )
        .padding(20)
        .frame(width: 600)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        #expect(rep.size.width == 600)
        guard let directory = ProcessInfo.processInfo.environment["GAUGE_HISTORY_RENDER_DIR"] else { return }
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("history-hover-five-lines.png"))
    }
}
