import SwiftUI

/// The panel's content: the chosen layout, with the search chip while something is typed.
struct SwitcherRootView: View {
    let switcher: AppSwitcher
    let layout: PanelLayout

    var body: some View {
        Group {
            if let session = switcher.session {
                content(session)
            }
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { layout.contentSize = $0 }
    }

    @ViewBuilder private func content(_ session: SessionState) -> some View {
        let metrics = SwitcherMetrics(scale: switcher.preferences.previewSize.scale)
        VStack(spacing: 8) {
            if !session.query.isEmpty {
                SearchChip(query: session.query, shown: session.shown.count, total: session.entries.count)
            }
            switch switcher.preferences.layout {
            case .previews:
                GridLayoutView(switcher: switcher, session: session, metrics: metrics, visible: layout.visibleFrame)
            case .icons, .simple:
                IconRowView(
                    switcher: switcher, session: session, metrics: metrics,
                    showsPreviews: switcher.preferences.layout == .icons)
            }
        }
        .animation(switcher.preferences.instantSelection ? nil : .easeOut(duration: 0.15), value: session.selection)
    }
}

/// Shows what's been typed, and how many entries match.
struct SearchChip: View {
    let query: String
    let shown: Int
    let total: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .bold))
            Text(verbatim: query)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 180)
            Text(verbatim: "\(shown)/\(total)")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.26), lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
    }
}

/// The frosted background of the switcher's surfaces.
struct PanelBackground: View {
    let radius: CGFloat
    var hairline = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                VisualEffect().clipShape(shape)
            }
        }
        .overlay(shape.strokeBorder(.primary.opacity(hairline ? 0.12 : 0), lineWidth: 1))
    }
}

/// A behind-window blur with the HUD material.
private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
