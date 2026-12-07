import AppKit
import SwiftUI

/// One item in a ``SideMenuController`` menu.
struct SideMenuItem: Identifiable {
    let id: String
    let title: String
    let isEnabled: Bool
    let action: @MainActor () -> Void
}

/// Where the side menu goes: a popover beside the dropdown, its arrow at the dropdown's
/// edge level with the hovered row, on whichever side has room.
enum SideMenuPlacement {
    /// The menu's padding around its items, the same on every side. A popover's bubble is
    /// at least about 60 points tall (room for its arrow and corners), so two 22-point items
    /// with this inset fill it exactly, with no space left over below them.
    static let inset: CGFloat = 8
    /// An item's height, as in a native menu.
    static let itemHeight: CGFloat = 22
    /// Space either side of an item's title, inside its highlight.
    static let itemPadding: CGFloat = 10
    /// The corner radius of an item's highlight.
    static let highlightRadius: CGFloat = 5
    /// Room the popover needs beyond its content: its arrow and margins.
    static let popoverAllowance: CGFloat = 24

    /// The side of the dropdown to open on: the right, unless the menu wouldn't fit there.
    static func edge(menuWidth: CGFloat, dropdown: CGRect, screen: CGRect) -> NSRectEdge {
        dropdown.maxX + menuWidth + popoverAllowance <= screen.maxX ? .maxX : .minX
    }

    /// What the popover points at, in the dropdown content's coordinates: the row's height
    /// across the whole content, so the arrow lands on the dropdown's edge, not inside it.
    static func positioningRect(row: CGRect, content: CGRect) -> CGRect {
        CGRect(x: content.minX, y: row.minY, width: content.width, height: row.height)
    }

    /// `view`'s bounds in screen coordinates.
    @MainActor static func screenRect(of view: NSView) -> CGRect {
        guard let window = view.window else { return .zero }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

/// After Esc closes the menu, it stays closed until the pointer leaves the row, as a
/// native submenu does; closing it can make the row report the pointer entering again.
struct SideMenuReopenGate {
    private(set) var allowsShow = true

    mutating func escaped() { allowsShow = false }
    mutating func rowExited() { allowsShow = true }
}

/// A small menu shown beside the dropdown after the pointer rests on a row, like a
/// submenu: it opens after ``showDelay``, and closes when the pointer has left both the
/// row and the menu for ``graceDelay``, after an item is chosen, on Esc, or when the
/// dropdown closes.
///
/// It is a popover of its own, so it has exactly the dropdown's background. It closes only
/// when told to, so the dropdown stays open, and the dropdown gets the keyboard back when
/// it closes.
@MainActor
final class SideMenuController {
    static let showDelay: Duration = .milliseconds(300)
    static let graceDelay: Duration = .milliseconds(250)

    /// Called when the menu appears or disappears, so the row can keep its highlight.
    var onVisibilityChange: ((Bool) -> Void)?

    private var popover: NSPopover?
    private let popoverDelegate = SideMenuPopoverDelegate()
    private weak var anchor: NSView?
    private weak var dropdownWindow: NSWindow?
    private var items: [SideMenuItem] = []
    private var isRowHovered = false
    private var isMenuHovered = false
    private var pending: Task<Void, Never>?
    private var keyMonitor: Any?
    private var dropdownObserver: (any NSObjectProtocol)?
    private var reopenGate = SideMenuReopenGate()

    var isVisible: Bool { popover != nil }

    init() {
        popoverDelegate.onClose = { [weak self] in self?.dismiss() }
    }

    /// The pointer entered or left the row, whose tracking view is `anchor`.
    func rowHovered(_ hovering: Bool, anchor: NSView, items: [SideMenuItem]) {
        isRowHovered = hovering
        self.anchor = anchor
        if hovering {
            self.items = items
            if !isVisible && reopenGate.allowsShow { schedule(after: Self.showDelay) { $0.show() } }
        } else {
            reopenGate.rowExited()
            scheduleHideIfLeft()
        }
    }

    /// Whether a key press is the side menu's own: Esc while it shows, so the first Esc
    /// closes it and the next reaches the dropdown, as with nested menus.
    static func consumesKey(_ keyCode: UInt16, menuVisible: Bool) -> Bool {
        menuVisible && keyCode == escapeKeyCode
    }

    private static let escapeKeyCode: UInt16 = 53

    /// Handles a key press in the app; returns whether the menu used it.
    func handleKeyDown(keyCode: UInt16) -> Bool {
        guard Self.consumesKey(keyCode, menuVisible: isVisible) else { return false }
        dismiss()
        reopenGate.escaped()
        return true
    }

    /// Closes the menu at once and gives the keyboard back to the dropdown.
    func dismiss() {
        pending?.cancel()
        pending = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let dropdownObserver { NotificationCenter.default.removeObserver(dropdownObserver) }
        dropdownObserver = nil
        guard let popover else { return }
        self.popover = nil
        popover.close()
        isMenuHovered = false
        if let dropdownWindow, dropdownWindow.isVisible { dropdownWindow.makeKey() }
        onVisibilityChange?(false)
    }

    private func menuHovered(_ hovering: Bool) {
        isMenuHovered = hovering
        if hovering {
            pending?.cancel()
        } else {
            scheduleHideIfLeft()
        }
    }

    private func scheduleHideIfLeft() {
        if isVisible {
            schedule(after: Self.graceDelay) { controller in
                if !controller.isRowHovered && !controller.isMenuHovered { controller.dismiss() }
            }
        } else {
            pending?.cancel()
        }
    }

    private func schedule(after delay: Duration, _ work: @escaping @MainActor (SideMenuController) -> Void) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            work(self)
        }
    }

    private func show() {
        guard isRowHovered, let anchor, let window = anchor.window, let content = window.contentView,
            let screen = window.screen
        else { return }
        let host = FirstMouseHostingView(
            rootView: SideMenuView(items: items) { [weak self] item in
                item.action()
                self?.dismiss()
            } onHover: { [weak self] hovering in
                self?.menuHovered(hovering)
            })
        let size = host.fittingSize
        host.frame.size = size
        let controller = NSViewController()
        controller.view = host
        // Hug the content: no space beyond the items and their inset.
        controller.preferredContentSize = size
        let popover = NSPopover()
        popover.contentViewController = controller
        popover.contentSize = size
        popover.behavior = .applicationDefined
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.delegate = popoverDelegate
        let row = anchor.convert(anchor.bounds, to: content)
        let edge = SideMenuPlacement.edge(
            menuWidth: host.frame.width, dropdown: SideMenuPlacement.screenRect(of: content),
            screen: screen.visibleFrame)
        self.popover = popover
        dropdownWindow = window
        popover.show(
            relativeTo: SideMenuPlacement.positioningRect(row: row, content: content.bounds), of: content,
            preferredEdge: edge)
        window.makeKey()
        watch(dropdown: window)
        onVisibilityChange?(true)
    }

    /// Esc goes to the side menu first; the menu closes with the dropdown.
    private func watch(dropdown window: NSWindow) {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let used = MainActor.assumeIsolated { self?.handleKeyDown(keyCode: keyCode) == true }
            return used ? nil : event
        }
        dropdownObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                if self?.dropdownWindow?.isVisible != true { self?.dismiss() }
            }
        }
    }
}

/// Tells the controller when its popover closes on its own.
private final class SideMenuPopoverDelegate: NSObject, NSPopoverDelegate {
    var onClose: (@MainActor () -> Void)?

    func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose?() }
    }
}

/// A hosting view that takes the first click, so a menu item works while the dropdown,
/// not the menu, is key.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The menu's look: the system menu font on the popover's own background, an accent
/// highlight on hover.
private struct SideMenuView: View {
    let items: [SideMenuItem]
    let onChoose: (SideMenuItem) -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                SideMenuRow(item: item) { onChoose(item) }
            }
        }
        .padding(SideMenuPlacement.inset)
        .fixedSize()
        .background { HoverTracker { hovering, _ in onHover(hovering) } }
    }
}

private struct SideMenuRow: View {
    let item: SideMenuItem
    let onChoose: () -> Void

    @State private var isHovering = false

    private var isHighlighted: Bool { isHovering && item.isEnabled }

    var body: some View {
        Button(action: onChoose) {
            Text(verbatim: item.title)
                .font(.system(size: NSFont.menuFont(ofSize: 0).pointSize))
                .foregroundStyle(item.isEnabled ? (isHighlighted ? Color.white : Color.primary) : Color.secondary)
                .lineLimit(1)
                .padding(.horizontal, SideMenuPlacement.itemPadding)
                .frame(maxWidth: .infinity, minHeight: SideMenuPlacement.itemHeight, alignment: .leading)
                .background {
                    if isHighlighted {
                        RoundedRectangle(cornerRadius: SideMenuPlacement.highlightRadius, style: .continuous)
                            .fill(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.isEnabled)
        .background { HoverTracker { hovering, _ in isHovering = hovering } }
    }
}
