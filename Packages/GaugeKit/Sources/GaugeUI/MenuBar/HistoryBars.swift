import SwiftUI

/// The Histogram menu bar meter: the item's caption stacked as three small capitals, then
/// its recent history as a row of thin bars, newest on the right, inside a faint frame.
/// Drawn in the menu bar's foreground colour, or red when `isWarning`, like the other meters.
public struct HistoryBars: View {
    private let caption: String
    private let values: [Double]
    private let range: ClosedRange<Double>
    private let isWarning: Bool

    /// Creates the meter for `values` plotted in `range`, captioned with `caption`'s
    /// first three letters.
    public init(caption: String, values: [Double], range: ClosedRange<Double>, isWarning: Bool = false) {
        self.caption = caption
        self.values = values
        self.range = range
        self.isWarning = isWarning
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

    /// The stacked caption: the first three letters, in capitals.
    nonisolated static func tag(_ caption: String) -> String {
        String(caption.prefix(3)).uppercased()
    }

    /// The meter.
    public var body: some View {
        let color = menuBarColor(isWarning: isWarning)
        HStack(spacing: Self.tagSpacing) {
            stackedTag.foregroundStyle(color)
            BarsShape(heights: Self.heights(values: values, range: range, count: Self.barCount))
                .fill(color)
                .frame(width: Self.plotWidth, height: Self.height - 2 * Self.inset)
                .padding(Self.inset)
                .overlay {
                    RoundedRectangle(cornerRadius: Self.cornerRadius)
                        .strokeBorder(color.opacity(Self.frameOpacity), lineWidth: Self.frameWidth)
                }
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityLabel(Text("Trend", bundle: .module))
    }

    private var stackedTag: some View {
        VStack(spacing: 0) {
            ForEach(Array(Self.tag(caption).enumerated()), id: \.offset) { _, letter in
                Text(verbatim: String(letter))
                    .font(.system(size: Self.tagFontSize, weight: .bold))
                    .frame(height: Self.height / 3)
            }
        }
        .fixedSize()
    }

    static let barCount = 16
    static let barWidth: CGFloat = 1.5
    static let barGap: CGFloat = 0.5
    private static let height: CGFloat = 16
    private static let inset: CGFloat = 2
    private static let cornerRadius: CGFloat = 2.5
    private static let frameWidth: CGFloat = 1
    private static let frameOpacity: Double = 0.4
    private static let tagFontSize: CGFloat = 6
    private static let tagSpacing: CGFloat = 1.5
    private static var plotWidth: CGFloat { CGFloat(barCount) * (barWidth + barGap) - barGap }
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
