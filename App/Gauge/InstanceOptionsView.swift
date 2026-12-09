import GaugeCore
import GaugeUI
import SwiftUI

/// The options popover of one menu bar instance or Combined reading, titled with its style:
/// the value, colour and graph width for graphs and meters, the colour, size and weight for
/// text styles, or a spacer's width.
struct InstanceOptionsView: View {
    /// Whose options are shown.
    enum Target {
        /// A menu bar instance or spacer, by id.
        case instance(String)
        /// A reading of the Combined item, by ``CombinedEntry`` id.
        case combinedEntry(String)
    }

    let model: SettingsModel
    let target: Target

    init(model: SettingsModel, instanceID: String) {
        self.model = model
        self.target = .instance(instanceID)
    }

    init(model: SettingsModel, combinedEntryID: String) {
        self.model = model
        self.target = .combinedEntry(combinedEntryID)
    }

    /// The instance's or spacer's id; empty for a Combined reading.
    private var instanceID: String {
        if case .instance(let id) = target { id } else { "" }
    }

    private var currentOptions: MenuBarOptions? {
        switch target {
        case .instance(let id): model.options(instanceID: id)
        case .combinedEntry(let id): model.combined.options(entryID: id)
        }
    }

    private func setShowValue(_ isOn: Bool) {
        switch target {
        case .instance(let id): model.setShowValue(isOn, instanceID: id)
        case .combinedEntry(let id): model.combined.setShowValue(isOn, entryID: id)
        }
    }

    private func setAppearance(_ appearance: MenuBarAppearance) {
        switch target {
        case .instance(let id): model.setAppearance(appearance, instanceID: id)
        case .combinedEntry(let id): model.combined.setAppearance(appearance, entryID: id)
        }
    }

    private func resetOptions() {
        switch target {
        case .instance(let id): model.resetOptions(instanceID: id)
        case .combinedEntry(let id): model.combined.resetOptions(entryID: id)
        }
    }

    private static let width: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let options = currentOptions {
                Text(options.style.displayName)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Form {
                    itemRows(options)
                }
                .formStyle(.columns)
            } else if case .instance = target {
                Text("Spacer")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Form {
                    spacerRows
                }
                .formStyle(.columns)
            }
        }
        .padding(20)
        .frame(width: Self.width, alignment: .leading)
    }

    // MARK: - Items

    @ViewBuilder private func itemRows(_ options: MenuBarOptions) -> some View {
        let style = options.style
        if style.showsOptionalValue {
            Toggle("Show value", isOn: showValueBinding(options))
            colorRows(options)
            if style == .graph || style == .histogram {
                Picker("Graph width", selection: appearanceBinding(options, \.graphWidth)) {
                    ForEach(MenuBarGraphWidth.allCases) { width in
                        Text(Self.name(width)).tag(width)
                    }
                }
            }
        } else {
            colorRows(options)
            Picker("Size", selection: appearanceBinding(options, \.textSize)) {
                Text("Small").tag(MenuBarTextSize.small)
                Text("Regular").tag(MenuBarTextSize.regular)
            }
            Picker("Weight", selection: weightBinding(options)) {
                Text("Regular").tag(MenuBarTextWeight.regular)
                Text("Medium").tag(MenuBarTextWeight.medium)
                Text("Semibold").tag(MenuBarTextWeight.semibold)
            }
        }
        Button("Reset") { resetOptions() }
            .disabled(!options.showValue && options.appearance == .standard)
    }

    /// "Menu bar text" or "Custom", and the colour well for a custom colour.
    @ViewBuilder private func colorRows(_ options: MenuBarOptions) -> some View {
        Picker("Colour", selection: customColorBinding(options)) {
            Text("Menu bar text").tag(false)
            Text("Custom").tag(true)
        }
        if let color = options.appearance.color {
            ColorPicker("Custom colour", selection: colorBinding(options, current: color), supportsOpacity: false)
        }
    }

    private static func name(_ width: MenuBarGraphWidth) -> LocalizedStringKey {
        switch width {
        case .narrow: "Narrow"
        case .regular: "Regular"
        case .wide: "Wide"
        }
    }

    /// The weight shown when none is chosen: the style's own.
    private static func defaultWeight(_ style: MenuBarStyle) -> MenuBarTextWeight {
        style == .labelValue ? .semibold : .regular
    }

    /// The colour a newly chosen custom colour starts as.
    private static let initialCustomColor = RGBAColor(red: 0, green: 0.48, blue: 1)

    private func showValueBinding(_ options: MenuBarOptions) -> Binding<Bool> {
        Binding(get: { options.showValue }, set: { setShowValue($0) })
    }

    private func appearanceBinding<Value>(
        _ options: MenuBarOptions, _ keyPath: WritableKeyPath<MenuBarAppearance, Value>
    ) -> Binding<Value> {
        Binding(
            get: { options.appearance[keyPath: keyPath] },
            set: { value in
                var appearance = options.appearance
                appearance[keyPath: keyPath] = value
                setAppearance(appearance)
            })
    }

    /// The chosen weight, or the style's own; choosing the style's own clears the choice.
    private func weightBinding(_ options: MenuBarOptions) -> Binding<MenuBarTextWeight> {
        let fallback = Self.defaultWeight(options.style)
        return Binding(
            get: { options.appearance.textWeight ?? fallback },
            set: { weight in
                var appearance = options.appearance
                appearance.textWeight = weight == fallback ? nil : weight
                setAppearance(appearance)
            })
    }

    private func customColorBinding(_ options: MenuBarOptions) -> Binding<Bool> {
        Binding(
            get: { options.appearance.color != nil },
            set: { isCustom in
                var appearance = options.appearance
                appearance.color = isCustom ? (appearance.color ?? Self.initialCustomColor) : nil
                setAppearance(appearance)
            })
    }

    private func colorBinding(_ options: MenuBarOptions, current: RGBAColor) -> Binding<Color> {
        Binding(
            get: { current.color },
            set: { color in
                var appearance = options.appearance
                appearance.color = color.rgbaColor ?? current
                setAppearance(appearance)
            })
    }

    // MARK: - Spacers

    @ViewBuilder private var spacerRows: some View {
        Picker("Width", selection: spacerWidthBinding) {
            ForEach(MenuBarSpacerWidth.allCases) { width in
                Text(Self.name(width)).tag(width)
            }
        }
        Button("Remove Spacer", role: .destructive) { model.removeInstance(instanceID) }
    }

    private static func name(_ width: MenuBarSpacerWidth) -> LocalizedStringKey {
        switch width {
        case .narrow: "Narrow"
        case .regular: "Regular"
        case .wide: "Wide"
        }
    }

    private var spacerWidthBinding: Binding<MenuBarSpacerWidth> {
        Binding(get: { model.spacerWidth(id: instanceID) }, set: { model.setSpacerWidth($0, id: instanceID) })
    }
}
