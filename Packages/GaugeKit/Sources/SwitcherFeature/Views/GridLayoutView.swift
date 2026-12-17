import SwiftUI

/// Window previews: a grid of cards, one per window. Rows that don't fit scroll.
struct GridLayoutView: View {
    let switcher: AppSwitcher
    let session: SessionState
    let metrics: SwitcherMetrics
    let visible: CGRect

    var body: some View {
        let entries = session.shown
        let columns = SwitcherGrid.columns(
            count: entries.count, fit: metrics.cardsAcross(visible), limit: switcher.preferences.maximumColumns)
        let rows = Int((Double(max(entries.count, 1)) / Double(columns)).rounded(.up))
        let gridHeight = CGFloat(rows) * metrics.cardSize.height + CGFloat(rows - 1) * metrics.spacing
        let shownHeight = min(gridHeight, metrics.maximumGridHeight(visible))
        let width = CGFloat(columns) * metrics.cardSize.width + CGFloat(columns - 1) * metrics.spacing
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(metrics.cardSize.width), spacing: metrics.spacing), count: columns),
                    spacing: metrics.spacing
                ) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { position, entry in
                        WindowCard(
                            switcher: switcher, entry: entry, position: position,
                            isSelected: position == session.selection,
                            isClosing: session.closing.contains(entry.id), metrics: metrics
                        )
                        .id(entry.id)
                    }
                }
            }
            .scrollDisabled(gridHeight <= shownHeight)
            .frame(width: width, height: shownHeight)
            .onChange(of: session.selection) { _, _ in
                guard let id = session.selected?.id else { return }
                proxy.scrollTo(id)
            }
        }
        .padding(metrics.padding)
        .background(
            PanelBackground(radius: SwitcherMetrics.panelRadius, hairline: !switcher.preferences.minimalPreviews)
        )
        .clipShape(RoundedRectangle(cornerRadius: SwitcherMetrics.panelRadius, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
        .padding(24)
        .onAppear { switcher.gridColumns = columns }
        .onChange(of: columns) { _, new in switcher.gridColumns = new }
        .overlay {
            if entries.isEmpty {
                (session.query.isEmpty ? Text("No open windows", bundle: .module) : Text("No matches", bundle: .module))
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
