import SwiftUI

/// A dropdown menu item drawn like an `NSMenuItem`: full width, accent highlight on hover,
/// shortcut glyphs on the right. Clicking runs the action and then `dismiss`.
public struct MenuItemRow: View {
    private let item: DropdownMenuItem
    private let dismiss: @MainActor () -> Void
    @State private var isHovered = false

    /// Creates a row for `item`; `dismiss` closes the dropdown after the action runs.
    public init(item: DropdownMenuItem, dismiss: @escaping @MainActor () -> Void) {
        self.item = item
        self.dismiss = dismiss
    }

    /// The height of one row, used to reserve room below the tiles.
    public nonisolated static var rowHeight: CGFloat { 22 }

    /// The shortcut as menus show it, modifiers in menu order (⌃⌥⇧⌘) then the key, e.g. "⌘,".
    public nonisolated static func shortcutText(_ shortcut: KeyboardShortcut) -> String {
        let modifiers: [(EventModifiers, String)] = [
            (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
        ]
        let prefix = modifiers.filter { shortcut.modifiers.contains($0.0) }.map(\.1).joined()
        return prefix + keyText(shortcut.key)
    }

    private nonisolated static func keyText(_ key: KeyEquivalent) -> String {
        let named: [(KeyEquivalent, String)] = [
            (.return, "↩"), (.escape, "⎋"), (.delete, "⌫"), (.deleteForward, "⌦"), (.tab, "⇥"),
            (.space, String(localized: "Space", bundle: .module)), (.upArrow, "↑"), (.downArrow, "↓"),
            (.leftArrow, "←"), (.rightArrow, "→"),
            (.home, "↖"), (.end, "↘"), (.pageUp, "⇞"), (.pageDown, "⇟"), (.clear, "⌧"),
        ]
        return named.first { $0.0 == key }?.1 ?? String(key.character).uppercased()
    }

    /// The row.
    public var body: some View {
        Button {
            item.action()
            dismiss()
        } label: {
            HStack {
                Text(item.title)
                Spacer(minLength: 16)
                if let shortcut = item.shortcut {
                    Text(verbatim: Self.shortcutText(shortcut))
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.white) : AnyShapeStyle(.secondary))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(isHovered ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            .background(
                isHovered ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.clear),
                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(item.shortcut)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
        .padding(.horizontal, 5)
    }
}
