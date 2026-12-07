import GaugeCore
import SwiftUI

/// Maps a fraction to the 0...1 range; non-finite values become 0.
private func clampedFraction(_ fraction: Double) -> Double {
    fraction.isFinite ? min(max(fraction, 0), 1) : 0
}

/// A circular capacity gauge sized for the menu bar, using the native SwiftUI `Gauge`.
public struct MeterRing: View {
    private let fraction: Double

    /// Creates a ring showing `fraction` (clamped to 0...1; non-finite reads as 0).
    public init(fraction: Double) {
        self.fraction = Self.clamped(fraction)
    }

    static func clamped(_ fraction: Double) -> Double { clampedFraction(fraction) }

    /// The ring gauge.
    public var body: some View {
        Gauge(value: fraction) { EmptyView() }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(.accentColor)
            .scaleEffect(16.0 / 40.0)
            .frame(width: 16, height: 16)
            .accessibilityValue(Formatters.percent(fraction))
    }
}

/// A linear capacity gauge sized for the menu bar, using the native SwiftUI `Gauge`.
public struct MeterBar: View {
    private let fraction: Double

    /// Creates a bar showing `fraction` (clamped to 0...1; non-finite reads as 0).
    public init(fraction: Double) {
        self.fraction = Self.clamped(fraction)
    }

    static func clamped(_ fraction: Double) -> Double { clampedFraction(fraction) }

    /// The bar gauge.
    public var body: some View {
        Gauge(value: fraction) { EmptyView() }
            .gaugeStyle(.accessoryLinearCapacity)
            .tint(.accentColor)
            .frame(width: 40, height: 16)
            .accessibilityValue(Formatters.percent(fraction))
    }
}
