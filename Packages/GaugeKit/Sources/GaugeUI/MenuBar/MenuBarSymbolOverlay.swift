import CoreGraphics
import SwiftUI

/// A small SF Symbol drawn on top of a menu bar item's symbol, for example the bolt on a
/// charging battery, so the symbol underneath stays readable.
///
/// The overlay is centred in ``region`` and knocked out of the symbol with a thin gap around
/// it (see ``haloWidth``), so it stays legible on solid and hollow parts alike and in light and
/// dark menu bars: the gap shows the menu bar through, whatever its colour.
public struct MenuBarSymbolOverlay: Sendable, Equatable {
    /// The overlay's SF Symbol, for example "bolt.fill".
    public var symbolName: String
    /// Where the overlay is centred, in unit coordinates of the symbol's frame (origin top
    /// left), for example a battery's body without its terminal.
    public var region: CGRect
    /// The overlay's height as a fraction of `region`'s height.
    public var heightFraction: Double
    /// The gap knocked out around the overlay, in points.
    public var haloWidth: Double

    /// Creates an overlay.
    public init(symbolName: String, region: CGRect, heightFraction: Double, haloWidth: Double = 0.75) {
        self.symbolName = symbolName
        self.region = region
        self.heightFraction = heightFraction
        self.haloWidth = haloWidth
    }
}

/// Draws a ``MenuBarSymbolOverlay`` over the view it overlays. Use it inside a compositing
/// group with the symbol, so the knockout cuts only the symbol.
struct MenuBarSymbolOverlayView: View {
    let overlay: MenuBarSymbolOverlay

    /// Unit offsets of the knockout copies: eight directions dilate the glyph evenly.
    private static let haloDirections: [CGSize] = [
        CGSize(width: -1, height: 0), CGSize(width: 1, height: 0), CGSize(width: 0, height: -1),
        CGSize(width: 0, height: 1), CGSize(width: -0.71, height: -0.71), CGSize(width: 0.71, height: -0.71),
        CGSize(width: -0.71, height: 0.71), CGSize(width: 0.71, height: 0.71),
    ]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let region = CGRect(
                x: overlay.region.minX * size.width, y: overlay.region.minY * size.height,
                width: overlay.region.width * size.width, height: overlay.region.height * size.height)
            let glyphHeight = region.height * overlay.heightFraction
            ZStack {
                ForEach(Self.haloDirections.indices, id: \.self) { index in
                    let direction = Self.haloDirections[index]
                    glyph(height: glyphHeight, maxWidth: region.width)
                        .offset(x: direction.width * overlay.haloWidth, y: direction.height * overlay.haloWidth)
                        .blendMode(.destinationOut)
                }
                glyph(height: glyphHeight, maxWidth: region.width)
            }
            .position(x: region.midX, y: region.midY)
        }
        .accessibilityHidden(true)
    }

    private func glyph(height: CGFloat, maxWidth: CGFloat) -> some View {
        Image(systemName: overlay.symbolName)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: maxWidth, maxHeight: height)
    }
}
