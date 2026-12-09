import GaugeCore
import SwiftUI

/// The menu bar's single colour: the foreground (or the instance's `custom` colour), or
/// system red when the item warns. Every menu bar graphic and value uses this, so the rule
/// lives in one place.
func menuBarColor(isWarning: Bool, custom: Color? = nil) -> Color { isWarning ? .red : (custom ?? .primary) }

extension RGBAColor {
    /// The colour as a SwiftUI colour in sRGB.
    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
}

extension Color {
    /// The colour's sRGB components, for saving a picked colour; nil when it can't be
    /// converted.
    public var rgbaColor: RGBAColor? {
        guard let srgb = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return RGBAColor(
            red: Double(srgb.redComponent), green: Double(srgb.greenComponent), blue: Double(srgb.blueComponent),
            alpha: Double(srgb.alphaComponent))
    }
}
