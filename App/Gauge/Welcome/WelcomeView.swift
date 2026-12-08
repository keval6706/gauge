import GaugeUI
import SwiftUI

/// The content of the Welcome window: the app icon, a greeting, one switch per menu bar item,
/// Launch at Login and Continue. macOS draws the window and the grouped form; this view sets
/// no background.
/// The content of the Welcome window: the app icon, a greeting, a two-column grid with one
/// card per menu bar item and its switch, Launch at Login, and Continue. macOS draws the
/// window; this view sets no window background. The cards use the system's own fill colour.
struct WelcomeView: View {
    private static let width: CGFloat = 520
    private static let iconSide: CGFloat = 76
    private static let continueWidth: CGFloat = 200
    /// Space between the icon, the title and the two lines under it.
    private static let headerSpacing: CGFloat = 6
    /// Margin on each side of the grid and the notes under it.
    private static let sidePadding: CGFloat = 36
    private static let bottomPadding: CGFloat = 24
    /// Space above and below the grid.
    private static let gridMargin: CGFloat = 16
    /// Space between cards, and between the notes under the grid.
    private static let cardSpacing: CGFloat = 8
    private static let cardCornerRadius: CGFloat = 9
    private static let cardPadding = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
    /// Space between a card's icon and its text.
    private static let iconSpacing: CGFloat = 10
    /// How much the icon of an item this Mac can't read is faded.
    private static let unavailableOpacity = 0.5

    /// How far a subtitle may shrink to stay on one line.
    private static let subtitleMinimumScale = 0.8

    private static let columns = [
        GridItem(.flexible(), spacing: cardSpacing), GridItem(.flexible(), spacing: cardSpacing),
    ]

    @Bindable var model: WelcomeModel
    /// Runs for Continue.
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            LazyVGrid(columns: Self.columns, spacing: Self.cardSpacing) {
                ForEach(model.rows) { row in
                    itemCard(row)
                }
                launchAtLoginCell
            }
            .padding(.vertical, Self.gridMargin)
            footer
        }
        .padding(.horizontal, Self.sidePadding)
        .padding(.bottom, Self.bottomPadding)
        .frame(width: Self.width)
    }

    private var header: some View {
        VStack(spacing: Self.headerSpacing) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: Self.iconSide, height: Self.iconSide)
                .accessibilityHidden(true)
            Text("Welcome to Gauge")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Text("Live system stats in your menu bar. Choose what to show.")
                Text("You can change this at any time in Settings.")
            }
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
    }

    private func itemCard(_ row: WelcomeModel.Row) -> some View {
        Toggle(isOn: Binding(get: { model.isOn(row) }, set: { model.setOn($0, row) })) {
            HStack(spacing: Self.iconSpacing) {
                SidebarIcon(symbolName: row.symbolName, tint: row.tint)
                    // A disabled switch greys its text, but not a coloured icon.
                    .opacity(row.isAvailable ? 1 : Self.unavailableOpacity)
                rowText(title: row.title, subtitle: row.subtitle)
            }
        }
        .welcomeSwitch()
        .disabled(!row.isAvailable)
        .padding(Self.cardPadding)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous))
    }

    /// The last cell of the grid. It has no card behind it: it isn't a menu bar item.
    private var launchAtLoginCell: some View {
        Toggle(isOn: $model.launchAtLogin) {
            rowText(title: "Launch at Login", subtitle: "Start Gauge when you log in")
        }
        .welcomeSwitch()
        .padding(Self.cardPadding)
    }

    private func rowText(title: LocalizedStringResource, subtitle: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                // "Not available on this Mac" is a little wider than a card's text column.
                .lineLimit(1)
                .minimumScaleFactor(Self.subtitleMinimumScale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        VStack(spacing: Self.cardSpacing) {
            if let error = model.launchAtLoginError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.showsNothing {
                Text("Gauge will have nothing in the menu bar. You can turn items on in Settings.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: onContinue) {
                Text("Continue")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .frame(width: Self.continueWidth)
            .padding(.top, Self.cardSpacing)
        }
    }
}

extension View {
    /// A small switch at the trailing edge of its cell, with the label filling the rest.
    fileprivate func welcomeSwitch() -> some View {
        toggleStyle(.switch)
            .controlSize(.small)
            .frame(maxWidth: .infinity)
    }
}
