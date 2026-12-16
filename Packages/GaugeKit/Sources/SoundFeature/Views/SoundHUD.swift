import AppKit
import SwiftUI

/// A brief on-screen notice, like the volume one macOS shows: a symbol and a line, low in the
/// middle of the screen with the pointer, gone after a moment. It never takes focus or clicks.
@MainActor
final class SoundHUD {
    /// How long a notice stays before fading.
    static let duration: TimeInterval = 1.3

    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    /// Shows `text` with `symbol`, replacing any notice showing.
    func show(symbol: String, text: String) {
        let panel = panel ?? makePanel()
        self.panel = panel
        let host = NSHostingView(rootView: SoundHUDView(symbol: symbol, text: text))
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(
                NSPoint(x: frame.midX - host.fittingSize.width / 2, y: frame.minY + frame.height * 0.14))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup {
                $0.duration = 0.25
                self?.panel?.animator().alphaValue = 0
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration, execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        return panel
    }
}

private struct SoundHUDView: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .regular))
                .symbolRenderingMode(.hierarchical)
            Text(verbatim: text)
                .font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(.primary)
        .frame(minWidth: 160, minHeight: 130)
        .padding(.horizontal, 18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(1)
    }
}
