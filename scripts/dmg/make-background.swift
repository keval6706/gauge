// Draws the background of the Gauge installer window (the .dmg's Finder window), at 1x and
// 2x, into scripts/dmg/background.png and background@2x.png. dmgbuild combines the two into
// one HiDPI TIFF. Finder draws the two icons and their names on top, at the positions in
// scripts/dmg/settings.py, so the arrow and text here are laid out around those positions.
//
// Run from the repository root after changing the design, and commit both images:
//   swift scripts/dmg/make-background.swift
import AppKit

/// The window's content size in points; settings.py uses the same size.
let size = NSSize(width: 640, height: 400)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let ink = color(0x121216)
let secondary = color(0x5C5C66)
let signalBlue = color(0x0A84FF)

/// Draws `text` centred horizontally in a box `width` wide whose top is `top` points down.
func drawCentred(_ text: String, font: NSFont, color: NSColor, top: CGFloat, width: CGFloat) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byWordWrapping
    let string = NSAttributedString(
        string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
    let box = NSRect(x: (size.width - width) / 2, y: top, width: width, height: 200)
    string.draw(with: box, options: [.usesLineFragmentOrigin])
}

/// The height `text` wraps to in a box `width` wide.
func height(of text: String, font: NSFont, width: CGFloat) -> CGFloat {
    let string = NSAttributedString(string: text, attributes: [.font: font])
    return ceil(
        string.boundingRect(
            with: NSSize(width: width, height: 200), options: [.usesLineFragmentOrigin]
        ).height)
}

func drawBackground() {
    let gradient = NSGradient(starting: color(0xFCFCFD), ending: color(0xECECF1))
    gradient?.draw(in: NSRect(origin: .zero, size: size), angle: 90)

    // The logo's arc, faint, behind the icons: centre (320, 391), radius 236, its ends at y 330.
    let arc = NSBezierPath()
    arc.appendArc(
        withCenter: NSPoint(x: 320, y: 391), radius: 236, startAngle: 180 + 15, endAngle: 360 - 15,
        clockwise: false)
    arc.lineWidth = 44
    arc.lineCapStyle = .round
    color(0x121216, alpha: 0.06).setStroke()
    arc.stroke()

    drawCentred(
        "Drag Gauge to Applications", font: .systemFont(ofSize: 22, weight: .semibold), color: ink,
        top: 40, width: size.width)
    drawCentred(
        "Then open it from your Applications folder.", font: .systemFont(ofSize: 13), color: secondary,
        top: 74, width: size.width)

    // The arrow between the icons, whose centres are at y 190.
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 246, y: 190))
    line.line(to: NSPoint(x: 380, y: 190))
    line.lineWidth = 3
    line.lineCapStyle = .round
    line.setLineDash([2, 9], count: 2, phase: 0)
    signalBlue.setStroke()
    line.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 374, y: 179))
    head.line(to: NSPoint(x: 390, y: 190))
    head.line(to: NSPoint(x: 374, y: 201))
    head.lineWidth = 3
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()

    let note =
        "First launch: if macOS can’t verify Gauge, click Done, then Open Anyway in "
        + "System Settings › Privacy & Security."
    let noteFont = NSFont.systemFont(ofSize: 11)
    let noteWidth: CGFloat = 600
    let noteHeight = height(of: note, font: noteFont, width: noteWidth)
    drawCentred(note, font: noteFont, color: secondary, top: size.height - 26 - noteHeight, width: noteWidth)
}

/// Renders the background at `scale` and writes it as a PNG at `path`.
func render(scale: CGFloat, to path: String) throws {
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap)
    else { throw CocoaError(.fileWriteUnknown) }
    bitmap.size = size
    let flipped = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = flipped
    let transform = NSAffineTransform()
    transform.translateX(by: 0, yBy: size.height * scale)
    transform.scaleX(by: scale, yBy: -scale)
    transform.concat()
    drawBackground()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.retagging(with: .sRGB)?.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: URL(fileURLWithPath: path))
}

let directory = "scripts/dmg"
try render(scale: 1, to: "\(directory)/background.png")
try render(scale: 2, to: "\(directory)/background@2x.png")
print("Wrote \(directory)/background.png and background@2x.png")
