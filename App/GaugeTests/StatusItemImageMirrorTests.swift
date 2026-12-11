import AppKit
import SwiftUI
import Testing

@testable import Gauge

/// Pins when the mirror redraws a status button's image for an appearance change.
///
/// With more than one display, macOS draws each status item again for the other menu bars
/// every time its image changes, and switches the button's appearance while it does. Setting
/// the image in answer to that switch, even to the same one, starts the next redraw, and
/// the app never goes idle.
@MainActor
@Suite(.serialized)
struct StatusItemImageMirrorTests {
    @Test func appearanceSwitchedAndRestoredKeepsTheImage() async throws {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let button = try #require(item.button)
        let mirror = StatusItemImageMirror(label: AnyView(Text(verbatim: "42%")), button: button)
        defer { mirror.stop() }
        await Self.drainMainQueue()
        let image = try #require(button.image)

        let original = button.appearance
        nonisolated(unsafe) var imageAssignments = 0
        let observation = button.observe(\.image) { _, _ in imageAssignments += 1 }
        defer { observation.invalidate() }
        button.appearance = Self.opposite(of: button)
        button.appearance = original
        await Self.drainMainQueue()

        #expect(imageAssignments == 0)
        #expect(button.image === image)
    }

    @Test func lastingAppearanceChangeDrawsANewImage() async throws {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let button = try #require(item.button)
        let mirror = StatusItemImageMirror(label: AnyView(Text(verbatim: "42%")), button: button)
        defer { mirror.stop() }
        await Self.drainMainQueue()
        let image = try #require(button.image)

        button.appearance = Self.opposite(of: button)
        await Self.drainMainQueue()

        #expect(button.image !== image)
    }

    private static func opposite(of button: NSStatusBarButton) -> NSAppearance? {
        let isDark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSAppearance(named: isDark ? .aqua : .darkAqua)
    }

    /// Lets work already queued on the main queue, and what it queues in turn, run.
    private static func drainMainQueue() async {
        for _ in 0..<5 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }
}
