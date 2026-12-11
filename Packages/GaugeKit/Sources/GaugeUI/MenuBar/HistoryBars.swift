import GaugeCore
import SwiftUI

/// The Histogram menu bar meter: recent history as a row of thin bars, newest on the right,
/// inside a faint frame. ``MenuBarLabel`` sets the item's symbol before it. Drawn in the menu
/// bar's foreground colour, or red when `isWarning`, like the other meters.
public struct HistoryBars: View {
    private let values: [Double]
    private let range: ClosedRange<Double>
    private let isWarning: Bool
    private let tint: Color?
    private let barCount: Int

    /// Creates the meter for the newest `barCount` of `values` plotted in `range`, in the
    /// foreground colour (or `tint`), or red when `isWarning`.
    public init(
        values: [Double], range: ClosedRange<Double>, isWarning: Bool = false, tint: Color? = nil,
        barCount: Int = HistoryBars.barCount
    ) {
        self.values = values
        self.range = range
        self.isWarning = isWarning
        self.tint = tint
        self.barCount = max(barCount, 1)
    }

    /// How many bars a histogram of `width` shows: 10, 16 or 24.
    public nonisolated static func barCount(for width: MenuBarGraphWidth) -> Int {
        switch width {
        case .narrow: 10
        case .regular: Self.barCount
        case .wide: 24
        }
    }

    /// The newest `count` samples (or fewer) as fractions of `range`, clamped to 0...1;
    /// a non-finite sample or an empty range reads as 0.
    nonisolated static func heights(values: [Double], range: ClosedRange<Double>, count: Int) -> [Double] {
        let span = range.upperBound - range.lowerBound
        return values.suffix(max(count, 0)).map { value in
            guard value.isFinite, span > 0 else { return 0 }
            return min(max((value - range.lowerBound) / span, 0), 1)
        }
    }

    /// The meter.
    public var body: some View {
        let color = menuBarColor(isWarning: isWarning, custom: tint)
        BarsShape(heights: Self.heights(values: values, range: range, count: barCount))
            .fill(color)
            .frame(width: Self.plotWidth(barCount), height: Self.height - 2 * Self.inset)
            .padding(Self.inset)
            .overlay {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(color.opacity(Self.frameOpacity), lineWidth: Self.frameWidth)
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Trend", bundle: .module))
    }

    /// Bars in a regular-width histogram.
    public nonisolated static let barCount = 16
    nonisolated static let barWidth: CGFloat = 1.5
    nonisolated static let barGap: CGFloat = 0.5
    private static let height: CGFloat = 16
    private static let inset: CGFloat = 2
    private static let cornerRadius: CGFloat = 2.5
    private static let frameWidth: CGFloat = 1
    private static let frameOpacity: Double = 0.4
    private static func plotWidth(_ count: Int) -> CGFloat { CGFloat(count) * (barWidth + barGap) - barGap }
}

/// Bars of `heights` (fractions), right-aligned so the newest sample is at the trailing edge.
private struct BarsShape: Shape {
    let heights: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = HistoryBars.barWidth + HistoryBars.barGap
        for (offset, height) in heights.reversed().enumerated() where height > 0 {
            let barHeight = max(rect.height * height, 0.5)
            let left = rect.maxX - CGFloat(offset) * step - HistoryBars.barWidth
            path.addRect(CGRect(x: left, y: rect.maxY - barHeight, width: HistoryBars.barWidth, height: barHeight))
        }
        return path
    }
}
