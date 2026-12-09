import CoreGraphics
import Foundation
import GaugeUI

/// The menu bar battery glyph: the level symbol, plus a bolt while charging or a plug while
/// plugged in but not charging, so the level stays visible in every state.
struct BatteryGlyph: Equatable, Sendable {
    /// What is drawn over the battery's body.
    enum Overlay: Equatable, Sendable {
        /// Nothing: running on battery power.
        case none
        /// A bolt: on external power and charging.
        case bolt
        /// A plug: on external power but not charging (held at a limit, on hold, or full).
        case plug

        /// The overlay's SF Symbol, or `nil` for none.
        var symbolName: String? {
            switch self {
            case .none: nil
            case .bolt: "bolt.fill"
            case .plug: "powerplug.fill"
            }
        }
    }

    /// The level symbol, `battery.0percent` to `battery.100percent`.
    let levelSymbol: String
    /// What is drawn over the level symbol.
    let overlay: Overlay

    /// The battery body without its terminal, in unit coordinates of the level symbols'
    /// frame (origin top left). Measured from `battery.100percent` in the 13 pt menu bar font
    /// at medium scale: a 22 × 11.25 pt frame with the body at x 1.5–18.25 pt, y 1.25–9.75 pt.
    static let bodyRegion = CGRect(x: 1.5 / 22, y: 1.25 / 11.25, width: 16.75 / 22, height: 8.5 / 11.25)
    /// The overlay's height as a fraction of the body's height.
    static let overlayHeightFraction = 0.6

    /// The glyph for a battery at `level` (0...1, clamped), rounded to the nearest quarter.
    /// Charging wins over plugged in; off external power there is no overlay.
    static func `for`(level: Double, isOnACPower: Bool, isCharging: Bool) -> BatteryGlyph {
        let clamped = level.isFinite ? min(max(level, 0), 1) : (level > 0 ? 1 : 0)
        let percent = Int((clamped * 4).rounded(.toNearestOrAwayFromZero)) * 25
        let overlay: Overlay = isCharging ? .bolt : (isOnACPower ? .plug : .none)
        return BatteryGlyph(levelSymbol: "battery.\(percent)percent", overlay: overlay)
    }

    /// The Gauge line icon the menu bar shows: the charging or plugged-in battery on external
    /// power, else the battery full (75% and up), half (50%) or low (25% and below).
    var symbolName: String {
        switch overlay {
        case .bolt: return "gauge.battery.charging"
        case .plug: return "gauge.battery.plugged"
        case .none:
            switch levelSymbol {
            case "battery.100percent", "battery.75percent": return "gauge.battery.full"
            case "battery.50percent": return "gauge.battery.half"
            default: return "gauge.battery.low"
            }
        }
    }

    /// The overlay as the menu bar draws it, or `nil` for none.
    var menuBarOverlay: MenuBarSymbolOverlay? {
        overlay.symbolName.map {
            MenuBarSymbolOverlay(
                symbolName: $0, region: Self.bodyRegion, heightFraction: Self.overlayHeightFraction)
        }
    }

    /// What VoiceOver reads after the charge: "charging", "plugged in", or `nil` on battery.
    var spokenStatus: String? {
        switch overlay {
        case .none: nil
        case .bolt: String(localized: "charging", bundle: .module)
        case .plug: String(localized: "plugged in", bundle: .module)
        }
    }
}
