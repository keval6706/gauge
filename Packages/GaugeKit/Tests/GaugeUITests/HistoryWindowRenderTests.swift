import AppKit
import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Renders the history window with fake data. Set GAUGE_HISTORY_RENDER_DIR to also write
/// history-window-{hour,month}-{light,dark}.png there for a visual check.
@Suite @MainActor struct HistoryWindowRenderTests {
    @Test(arguments: [HistoryRange.hour, .month], [ColorScheme.light, .dark])
    func rendersWithAGap(range: HistoryRange, scheme: ColorScheme) throws {
        let view = HistoryPreviewData.window(range)
            .frame(width: 600, height: 520)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, scheme)
        let image = try #require(Self.render(view, dark: scheme == .dark))
        #expect(image.size.width == 600)
        guard let directory = ProcessInfo.processInfo.environment["GAUGE_HISTORY_RENDER_DIR"] else { return }
        let name = "history-window-\(range == .hour ? "hour" : "month")-\(scheme == .dark ? "dark" : "light").png"
        let rep = try #require(image.representations.first as? NSBitmapImageRep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
    }

    /// Draws `view` through a real hosting view, so AppKit-backed controls like the segmented
    /// picker render too (ImageRenderer draws them as placeholders).
    private static func render(_ view: some View, dark: Bool) -> NSImage? {
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(x: 0, y: 0, width: 600, height: 520)
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        let image = NSImage(size: host.bounds.size)
        image.addRepresentation(rep)
        return image
    }
}
