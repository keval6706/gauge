import GaugeUI
import SwiftUI

/// How Settings groups are drawn: translucent Liquid Glass cards on macOS 26 and later,
/// opaque cards on earlier versions. The window layout sets it for its pages.
enum SettingsGroupAppearance {
    /// Light translucent fill and a faint bright rim, over the glass window (macOS 26+).
    case glass
    /// An opaque card with a hairline border, over the window background (macOS 14–15).
    case classic

    /// Corner radius of a group's card.
    var cornerRadius: CGFloat {
        switch self {
        case .glass: 16
        case .classic: 10
        }
    }
}

extension EnvironmentValues {
    /// How the Settings groups below are drawn.
    @Entry var settingsGroupAppearance: SettingsGroupAppearance = .classic
    /// The space around a Settings page's groups, set by the window layout.
    @Entry var settingsPageMargins = EdgeInsets(top: 0, leading: 22, bottom: 22, trailing: 22)
}

/// One group of a Settings page: an optional small title above a rounded card holding
/// rows separated by hairlines, like a grouped `Form` section in System Settings.
///
/// Rows keep the standard controls (switches, pop-up buttons, sliders, buttons); the
/// group only lays them out, label leading and control trailing, and draws the card.
struct SettingsGroup<Content: View>: View {
    /// Space between the title and the card.
    private static var titleSpacing: CGFloat { 5 }
    /// The title's inset from the card's leading edge.
    private static var titleLeading: CGFloat { 4 }

    @Environment(\.settingsGroupAppearance) private var appearance
    private let title: Text?
    private let content: Content

    /// A group without a title.
    init(@ViewBuilder content: () -> Content) {
        self.title = nil
        self.content = content()
    }

    /// A group with a title, for example "Menu Bar Style".
    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = Text(title)
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.titleSpacing) {
            if let title {
                title
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, Self.titleLeading)
                    .accessibilityAddTraits(.isHeader)
            }
            SettingsRows {
                content
            }
            .labeledContentStyle(SettingsRowLabeledContentStyle())
            .toggleStyle(SettingsSwitchToggleStyle())
            // Row text in the primary label colour rather than the window material's
            // vibrant tone, which washes it out over the glass.
            .foregroundStyle(Color.primary)
            .environment(\.backgroundMaterial, nil)
            .settingsSurface(in: RoundedRectangle(cornerRadius: appearance.cornerRadius, style: .continuous))
        }
    }
}

/// A settings row: the label leading, the control trailing, as in a grouped `Form`.
/// Toggles (`SettingsSwitchToggleStyle`) and `SettingsPicker`s build their own
/// `LabeledContent`, so they are laid out through this style on every macOS.
struct SettingsRowLabeledContentStyle: LabeledContentStyle {
    /// The least space between a label and its control.
    private static var spacing: CGFloat { 12 }

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Self.spacing) {
            configuration.label
            Spacer(minLength: 0)
            configuration.content
        }
    }
}

/// A settings row's toggle: the standard switch at the size a grouped `Form`
/// uses, laid out by `SettingsRowLabeledContentStyle` like any other row.
struct SettingsSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            // Only the switch is reduced, to the size a grouped `Form` uses; the label keeps the
            // row's text size.
            Toggle(configuration)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
        } label: {
            configuration.label
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Draws a Settings surface (a group's card, the sidebar panel) behind the view, in
    /// `shape` and the current `settingsGroupAppearance`, and clips the view to it.
    func settingsSurface(in shape: some Shape) -> some View {
        modifier(SettingsSurface(shape: shape))
    }
}

/// A Settings surface: on glass, a light translucent fill that the desktop tints through
/// the window, a faint rim and a brighter top edge; on classic, an opaque card.
private struct SettingsSurface<SurfaceShape: Shape>: ViewModifier {
    /// Width of the rim around the card.
    private static var rimWidth: CGFloat { 0.5 }
    /// Height of the brighter rim along a glass card's top edge.
    private static var topRimWidth: CGFloat { 1 }
    /// How far down the sides the top edge's highlight reaches.
    private static var topRimHeight: CGFloat { 6 }

    let shape: SurfaceShape

    @Environment(\.settingsGroupAppearance) private var appearance
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background(fill, in: shape)
            .overlay {
                // Stroked at twice the width and clipped below, leaving the inner half.
                shape.stroke(rim, lineWidth: 2 * (contrast == .increased ? 1 : Self.rimWidth))
            }
            .overlay {
                if appearance == .glass, contrast != .increased {
                    // The glass edge catching the light along the top.
                    shape.stroke(topRim, lineWidth: 2 * Self.topRimWidth)
                        .mask(alignment: .top) {
                            Rectangle().frame(height: Self.topRimHeight)
                        }
                }
            }
            .clipShape(shape)
    }

    private var isDark: Bool { colorScheme == .dark }

    private var fill: Color {
        if reduceTransparency || (appearance == .classic && !isDark) {
            return Color(nsColor: .controlBackgroundColor)
        }
        switch appearance {
        case .glass: return .white.opacity(isDark ? 0.08 : 0.5)
        case .classic: return .white.opacity(0.05)
        }
    }

    private var rim: Color {
        if contrast == .increased {
            return Color(nsColor: .separatorColor)
        }
        switch appearance {
        case .glass: return .white.opacity(isDark ? 0.08 : 0.25)
        case .classic: return .primary.opacity(isDark ? 0.06 : 0.07)
        }
    }

    private var topRim: Color {
        .white.opacity(isDark ? 0.2 : 0.5)
    }
}

/// A Settings page: its groups, 16 pt apart, scrolling under the page title, inset by
/// the window layout's `settingsPageMargins`.
struct SettingsPage<Content: View>: View {
    /// Space between groups.
    static var groupSpacing: CGFloat { 16 }

    @Environment(\.settingsPageMargins) private var margins
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Self.groupSpacing) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(margins)
        }
    }
}

#Preview("Groups, glass") {
    SettingsGroupPreview()
        .environment(\.settingsGroupAppearance, .glass)
        .background(.ultraThinMaterial)
}

#Preview("Groups, classic") {
    SettingsGroupPreview()
        .environment(\.settingsGroupAppearance, .classic)
        .background(Color(nsColor: .windowBackgroundColor))
}

/// Sample groups for the previews.
private struct SettingsGroupPreview: View {
    @State private var isOn = true
    @State private var choice = 2

    var body: some View {
        SettingsPage {
            SettingsGroup {
                Toggle(isOn: $isOn) { Text(verbatim: "Launch at login") }
            }
            SettingsGroup {
                SettingsPicker(selection: $choice) {
                    Text(verbatim: "1 second").tag(1)
                    Text(verbatim: "2 seconds").tag(2)
                } label: {
                    Text(verbatim: "Update interval")
                }
                LabeledContent {
                    Button {
                    } label: {
                        Text(verbatim: "Quit")
                    }
                } label: {
                    Text(verbatim: "Quit Gauge")
                }
            }
        }
        .frame(width: 500, height: 200)
    }
}
