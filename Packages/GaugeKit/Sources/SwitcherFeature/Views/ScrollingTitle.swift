import AppKit
import SwiftUI

/// A one-line title that, while its card is hovered and the title is too long to fit, slides
/// along so the whole of it can be read. Still under Reduce Motion.
struct ScrollingTitle: View {
    let text: String
    let isSelected: Bool
    let isHovered: Bool
    let width: CGFloat

    /// Points moved per second, the gap between the repeats, and the pause at each start.
    nonisolated static let speed: CGFloat = 26
    nonisolated static let gap: CGFloat = 20
    nonisolated static let hold: TimeInterval = 0.4

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoverStart = Date.now

    private var font: Font { .system(size: 13, weight: isSelected ? .semibold : .regular) }

    private var textWidth: CGFloat {
        let nsFont = NSFont.systemFont(ofSize: 13, weight: isSelected ? .semibold : .regular)
        return (text as NSString).size(withAttributes: [.font: nsFont]).width
    }

    var body: some View {
        let overflows = textWidth > width
        Group {
            if isHovered && overflows && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    let offset = Self.offset(
                        elapsed: context.date.timeIntervalSince(hoverStart), cycle: textWidth + Self.gap)
                    HStack(spacing: Self.gap) {
                        label
                        label
                    }
                    .fixedSize()
                    .offset(x: -offset)
                    .frame(width: width, alignment: .leading)
                    .clipped()
                }
            } else {
                label.truncationMode(.middle)
            }
        }
        .frame(width: width)
        .onChange(of: isHovered) { _, hovered in if hovered { hoverStart = .now } }
        .onChange(of: text) { _, _ in hoverStart = .now }
    }

    private var label: some View {
        Text(verbatim: text)
            .font(font)
            .foregroundStyle(isSelected ? .primary : .secondary)
            .lineLimit(1)
    }

    /// How far the text has moved after `elapsed` seconds: it waits at each start, then moves
    /// one full cycle and starts again.
    nonisolated static func offset(elapsed: TimeInterval, cycle: CGFloat) -> CGFloat {
        guard cycle > 0 else { return 0 }
        let moving = TimeInterval(cycle / speed)
        let period = hold + moving
        let phase = elapsed.truncatingRemainder(dividingBy: period)
        return phase <= hold ? 0 : CGFloat(phase - hold) * speed
    }
}
