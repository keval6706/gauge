import Foundation

/// How wide a menu bar Graph or Histogram is drawn.
public enum MenuBarGraphWidth: String, Sendable, CaseIterable, Identifiable {
    case narrow
    case regular
    case wide

    /// Stable identifier, equal to the raw value.
    public var id: String { rawValue }
}

/// The size of the text in the Symbol & Value and Label & Value styles.
public enum MenuBarTextSize: String, Sendable, CaseIterable, Identifiable {
    case small
    case regular

    /// Stable identifier, equal to the raw value.
    public var id: String { rawValue }
}

/// The weight of the value text in the Symbol & Value and Label & Value styles.
public enum MenuBarTextWeight: String, Sendable, CaseIterable, Identifiable {
    case regular
    case medium
    case semibold

    /// Stable identifier, equal to the raw value.
    public var id: String { rawValue }
}

/// How wide a menu bar spacer is.
public enum MenuBarSpacerWidth: String, Sendable, CaseIterable, Identifiable {
    case narrow
    case regular
    case wide

    /// Stable identifier, equal to the raw value.
    public var id: String { rawValue }

    /// The spacer's width in points: 8, 16 or 24.
    public var points: Double {
        switch self {
        case .narrow: 8
        case .regular: 16
        case .wide: 24
        }
    }
}

/// A colour as sRGB components in 0...1, stored as `#RRGGBBAA`.
public struct RGBAColor: Sendable, Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    /// Creates a colour from components in 0...1.
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Parses `#RRGGBBAA`; nil for anything else.
    public init?(hex: String) {
        guard hex.count == 9, hex.first == "#", let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        func component(_ shift: UInt32) -> Double { Double((value >> shift) & 0xFF) / 255 }
        self.init(red: component(24), green: component(16), blue: component(8), alpha: component(0))
    }

    /// `#RRGGBBAA`, with each component clamped to 0...1 (non-finite reads as 0).
    public var hex: String {
        let bytes = [red, green, blue, alpha].map { component -> Int in
            let clamped = component.isFinite ? min(max(component, 0), 1) : 0
            return Int((clamped * 255).rounded())
        }
        return "#" + bytes.map { String(format: "%02X", $0) }.joined()
    }
}

/// One menu bar item instance's look beyond its style: its colour, how wide its graph is,
/// and its text size and weight. ``standard`` draws exactly as items did before these options.
public struct MenuBarAppearance: Sendable, Equatable {
    /// A colour replacing the menu bar's text colour, or nil for the menu bar's own. The
    /// warning red still wins.
    public var color: RGBAColor?
    /// The width of a Graph or Histogram.
    public var graphWidth: MenuBarGraphWidth
    /// The size of Symbol & Value and Label & Value text.
    public var textSize: MenuBarTextSize
    /// The weight of Symbol & Value and Label & Value values, or nil for the style's own.
    public var textWeight: MenuBarTextWeight?

    /// Creates an appearance.
    public init(
        color: RGBAColor? = nil, graphWidth: MenuBarGraphWidth = .regular, textSize: MenuBarTextSize = .regular,
        textWeight: MenuBarTextWeight? = nil
    ) {
        self.color = color
        self.graphWidth = graphWidth
        self.textSize = textSize
        self.textWeight = textWeight
    }

    /// The menu bar's own colour, regular width and size, and the style's own weight.
    public static let standard = MenuBarAppearance()
}
