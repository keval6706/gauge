import AppKit

/// The status item shown when every feature item is hidden, so Gauge never locks the
/// user out: its standard menu opens Settings (to turn an item back on) or quits.
@MainActor
final class FallbackStatusItem: NSObject {
    /// The status item's button, which can host helper views.
    var button: NSStatusBarButton? { statusItem.button }

    private let statusItem: NSStatusItem
    private let openSettings: @MainActor () -> Void

    /// Adds the item to the menu bar. `openSettings` runs for "Gauge Settings…".
    init(openSettings: @escaping @MainActor () -> Void) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.openSettings = openSettings
        super.init()
        statusItem.autosaveName = "gauge.fallback"
        if let button = statusItem.button {
            let name = String(localized: "Gauge")
            button.image = Self.menuBarGlyph(accessibilityDescription: name)
            button.setAccessibilityLabel(name)
        }
        statusItem.menu = makeMenu()
    }

    /// The brand single-colour mark as a template image, falling back to the SF Symbol if the
    /// asset is missing.
    private static func menuBarGlyph(accessibilityDescription: String) -> NSImage? {
        guard let glyph = NSImage(named: "MenuBarGlyph") else {
            return NSImage(
                systemSymbolName: "gauge.with.dots.needle.50percent",
                accessibilityDescription: accessibilityDescription)
        }
        glyph.size = NSSize(width: glyphSide, height: glyphSide)
        glyph.isTemplate = true
        glyph.accessibilityDescription = accessibilityDescription
        return glyph
    }

    /// Menu bar glyph size in points; the artwork has padding inside its square.
    private static let glyphSide: CGFloat = 20

    /// Takes the item out of the menu bar.
    func remove() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let settings = NSMenuItem(
            title: String(localized: "Gauge Settings…"), action: #selector(openSettingsFromMenu),
            keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        // No target: the action travels the responder chain to NSApp.
        menu.addItem(
            NSMenuItem(
                title: String(localized: "Quit Gauge"), action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"))
        return menu
    }

    @objc private func openSettingsFromMenu() {
        openSettings()
    }
}
