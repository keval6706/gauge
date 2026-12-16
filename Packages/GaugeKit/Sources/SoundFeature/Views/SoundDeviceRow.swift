import GaugeUI
import SwiftUI
import SystemKit

/// A device in the Output or Microphone list, as in Control Center: a round icon, filled with
/// the accent colour when the device is in use, its name and how it connects. Click to use it.
struct SoundDeviceRow: View {
    let name: String
    let kind: LocalizedStringResource?
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    /// A row for `device`, captioned with how it connects.
    init(device: AudioDevice, symbol: String, isSelected: Bool, action: @escaping () -> Void) {
        self.init(
            name: device.name, kind: Self.kind(device.transport), symbol: symbol, isSelected: isSelected, action: action
        )
    }

    /// A row named `name`, such as Default Output.
    init(
        name: String, kind: LocalizedStringResource?, symbol: String, isSelected: Bool, action: @escaping () -> Void
    ) {
        self.name = name
        self.kind = kind
        self.symbol = symbol
        self.isSelected = isSelected
        self.action = action
    }

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.1)))
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let kind {
                        Text(kind)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.primary.opacity(isHovering ? 0.07 : 0))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background { HoverTracker { hovering, _ in isHovering = hovering } }
        .padding(.horizontal, -5)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// How a device connects, as a short caption; nil when there's nothing useful to say.
    static func kind(_ transport: AudioTransport) -> LocalizedStringResource? {
        switch transport {
        case .builtIn: LocalizedStringResource("Built-in", bundle: .soundFeature)
        case .usb: "USB"
        case .bluetooth: "Bluetooth"
        case .airPlay: "AirPlay"
        case .hdmi: "HDMI"
        case .displayPort: "DisplayPort"
        case .thunderbolt: "Thunderbolt"
        case .virtual: LocalizedStringResource("Virtual", bundle: .soundFeature)
        case .aggregate: LocalizedStringResource("Aggregate", bundle: .soundFeature)
        case .other: nil
        }
    }
}
