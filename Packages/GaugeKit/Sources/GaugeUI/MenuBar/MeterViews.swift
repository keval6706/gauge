import GaugeCore
import SwiftUI

/// Maps a fraction to the 0...1 range; non-finite values become 0.
private func clampedFraction(_ fraction: Double) -> Double {
    fraction.isFinite ? min(max(fraction, 0), 1) : 0
}

/// The menu bar's single colour: the foreground, or system red past the warning threshold.
private func meterColor(isWarning: Bool) -> Color { isWarning ? .red : .primary }

/// A 16 pt circular capacity gauge for the menu bar, using the native SwiftUI `Gauge`.
public struct MeterRing: View {
    private let fraction: Double
    private let isWarning: Bool

    /// Creates a ring showing `fraction` (clamped to 0...1; non-finite reads as 0),
    /// drawn in the foreground colour, or red when `isWarning`.
    public init(fraction: Double, isWarning: Bool = false) {
        self.fraction = Self.clamped(fraction)
        self.isWarning = isWarning
    }

    static func clamped(_ fraction: Double) -> Double { clampedFraction(fraction) }

    /// The ring gauge.
    public var body: some View {
        Gauge(value: fraction) { EmptyView() }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(meterColor(isWarning: isWarning))
            .scaleEffect(Self.size / 40)
            .frame(width: Self.size, height: Self.size)
            .accessibilityValue(Formatters.percent(fraction))
    }

    private static let size: CGFloat = 16
}

/// A thin, 16 pt tall vertical capacity bar for the menu bar, filling from the bottom.
///
/// SwiftUI's `Gauge` and `ProgressView` styles are all horizontal, so this is a
/// capsule track with a fill scaled to the fraction.
public struct MeterBar: View {
    private let fraction: Double
    private let isWarning: Bool

    /// Creates a bar showing `fraction` (clamped to 0...1; non-finite reads as 0),
    /// drawn in the foreground colour, or red when `isWarning`.
    public init(fraction: Double, isWarning: Bool = false) {
        self.fraction = Self.clamped(fraction)
        self.isWarning = isWarning
    }

    static func clamped(_ fraction: Double) -> Double { clampedFraction(fraction) }

    /// The bar gauge.
    public var body: some View {
        let color = meterColor(isWarning: isWarning)
        ZStack(alignment: .bottom) {
            Rectangle().fill(color.opacity(0.25))
            Rectangle().fill(color).scaleEffect(x: 1, y: fraction, anchor: .bottom)
        }
        .clipShape(Capsule())
        .frame(width: Self.width, height: Self.height)
        .accessibilityElement()
        .accessibilityValue(Formatters.percent(fraction))
    }

    private static let width: CGFloat = 5
    private static let height: CGFloat = 16
}
