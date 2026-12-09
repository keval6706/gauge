import GaugeCore
import SwiftUI

/// Maps a fraction to the 0...1 range; non-finite values become 0.
private func clampedFraction(_ fraction: Double) -> Double {
    fraction.isFinite ? min(max(fraction, 0), 1) : 0
}

/// A small circular capacity gauge for the menu bar, sized to match SF Symbol
/// icons in the status bar (about 15 pt across, like the neighbouring icons).
public struct MeterRing: View {
    private let fraction: Double
    private let isWarning: Bool
    private let tint: Color?

    /// Creates a ring showing `fraction` (clamped to 0...1; non-finite reads as 0),
    /// drawn in the foreground colour (or `tint`), or red when `isWarning`.
    public init(fraction: Double, isWarning: Bool = false, tint: Color? = nil) {
        self.fraction = Self.clamped(fraction)
        self.isWarning = isWarning
        self.tint = tint
    }

    static func clamped(_ fraction: Double) -> Double { clampedFraction(fraction) }

    /// The ring gauge: a faint full track with the filled arc on top, starting at 12 o'clock.
    public var body: some View {
        let color = menuBarColor(isWarning: isWarning, custom: tint)
        ZStack {
            Circle().stroke(color.opacity(Self.trackOpacity), lineWidth: Self.lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(Self.lineWidth / 2)
        .frame(width: Self.diameter, height: Self.diameter)
        .accessibilityValue(Formatters.percent(fraction))
    }

    /// Outer diameter, matching the cap height of neighbouring status-bar icons.
    private static let diameter: CGFloat = 15
    private static let lineWidth: CGFloat = 2.5
    private static let trackOpacity: Double = 0.3
}

/// A thin, 16 pt tall vertical capacity bar for the menu bar, filling from the bottom.
///
/// SwiftUI's `Gauge` and `ProgressView` styles are all horizontal, so this is a
/// capsule track with a fill scaled to the fraction.
public struct MeterBar: View {
    private let fraction: Double
    private let isWarning: Bool
    private let tint: Color?

    /// Creates a bar showing `fraction` (clamped to 0...1; non-finite reads as 0),
    /// drawn in the foreground colour (or `tint`), or red when `isWarning`.
    public init(fraction: Double, isWarning: Bool = false, tint: Color? = nil) {
        self.fraction = Self.clamped(fraction)
        self.isWarning = isWarning
        self.tint = tint
    }

    static func clamped(_ fraction: Double) -> Double { clampedFraction(fraction) }

    /// The bar gauge.
    public var body: some View {
        let color = menuBarColor(isWarning: isWarning, custom: tint)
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

/// Two small dots stacked, each filled while its indicator is on and outlined while off,
/// for example memory paging in (top) and out (bottom). Drawn in the foreground colour
/// (or `tint`), or red when `isWarning`.
public struct MeterDots: View {
    private let activity: MenuBarActivity
    private let isWarning: Bool
    private let tint: Color?

    /// Creates the dots for `activity`.
    public init(activity: MenuBarActivity, isWarning: Bool = false, tint: Color? = nil) {
        self.activity = activity
        self.isWarning = isWarning
        self.tint = tint
    }

    /// The two dots.
    public var body: some View {
        let color = menuBarColor(isWarning: isWarning, custom: tint)
        VStack(spacing: Self.spacing) {
            dot(isOn: activity.top, color: color)
            dot(isOn: activity.bottom, color: color)
        }
        .frame(width: Self.diameter, height: Self.height)
    }

    @ViewBuilder private func dot(isOn: Bool, color: Color) -> some View {
        if isOn {
            Circle().fill(color).frame(width: Self.diameter, height: Self.diameter)
        } else {
            Circle()
                .strokeBorder(color, lineWidth: Self.lineWidth)
                .frame(width: Self.diameter, height: Self.diameter)
        }
    }

    /// Each dot's diameter.
    static let diameter: CGFloat = 6
    /// The gap between the dots.
    static let spacing: CGFloat = 2
    /// The height of both dots and the gap.
    static var height: CGFloat { 2 * diameter + spacing }
    private static let lineWidth: CGFloat = 1
}
