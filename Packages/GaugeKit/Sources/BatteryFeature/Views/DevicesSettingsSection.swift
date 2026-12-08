import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// The Devices part of the Battery page: the devices shown in the menu bar above the
/// connected ones that are not, a device moved between them by dragging, and the red
/// warning every device shares.
///
/// Like Menu Bar Order, the rows are drawn by one view and moved with a plain drag
/// gesture, so a drop lands wherever it is released: in the upper or lower list,
/// whichever half the pointer is over.
struct DevicesSettingsSection: View {
    let devices: DeviceBatteryModel
    let settings: SettingsStore

    var body: some View {
        Section {
            DevicesTransferList(devices: devices, settings: settings)
            DeviceWarningRow(devices: devices, settings: settings)
        } header: {
            Text(LocalizedStringResource("Devices", bundle: .batteryFeature))
        } footer: {
            Text(
                LocalizedStringResource(
                    "Drag a device to show it in the menu bar or remove it.", bundle: .batteryFeature)
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        // Devices are read while the page is open: levels every 2 s, the Bluetooth report
        // when the page opens and then at most every 30 s.
        .task {
            var forceReport = true
            while !Task.isCancelled {
                await devices.refresh(forceReport: forceReport)
                forceReport = false
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

/// One row of either list.
private struct DeviceRowContent: Identifiable {
    let id: String
    let name: String
    let symbolName: String
    /// The level, or nil while the device is not connected.
    let level: Double?
}

private struct DevicesTransferList: View {
    let devices: DeviceBatteryModel
    let settings: SettingsStore

    /// The row being dragged: which list it started in, its place there, and how far the
    /// pointer has moved.
    private struct Drag: Equatable {
        let id: String
        let side: TransferLists.Side
        let index: Int
        var offset: CGFloat
    }

    @State private var drag: Drag?

    private static let space = "deviceLists"
    private static let rowHeight: CGFloat = 36
    private static let headerHeight: CGFloat = 28
    private static let iconMargin = (rowHeight - SidebarIcon.Size.row.side) / 2

    var body: some View {
        let shown = shownRows
        let available = availableRows
        VStack(spacing: 0) {
            block(.shown, rows: shown, empty: LocalizedStringResource("None", bundle: .batteryFeature))
            block(
                .available, rows: available,
                empty: LocalizedStringResource(
                    "Connected Bluetooth devices that report a battery appear here.", bundle: .batteryFeature))
        }
        .coordinateSpace(.named(Self.space))
        .padding(.vertical, -Self.iconMargin)
    }

    /// Chosen devices, in menu bar order.
    private var shownRows: [DeviceRowContent] {
        let known = settings.knownDevices
        let ids = MenuBarOrder.arrange(
            devices.chosenIDs, id: DeviceBatteryModel.itemID, savedOrder: settings.menuBarOrder)
        return ids.compactMap { id in
            known[id].map { content(id: id, name: $0.name, kind: DeviceKind(rawValue: $0.kind) ?? .other) }
        }
    }

    /// Connected devices that are not chosen.
    private var availableRows: [DeviceRowContent] {
        devices.connected.filter { !devices.isChosen($0.id) }.map { content(id: $0.id, name: $0.name, kind: $0.kind) }
    }

    private func content(id: String, name: String, kind: DeviceKind) -> DeviceRowContent {
        DeviceRowContent(
            id: id, name: name, symbolName: DeviceMenuBarItems.symbolName(kind: kind, name: name),
            level: devices.device(id)?.level)
    }

    private func block(_ side: TransferLists.Side, rows: [DeviceRowContent], empty: LocalizedStringResource)
        -> some View
    {
        VStack(spacing: 0) {
            Text(side == .shown ? Self.showTitle : Self.availableTitle)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: Self.headerHeight, alignment: .bottomLeading)
                .accessibilityAddTraits(.isHeader)
            if rows.isEmpty {
                Text(empty)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                rowView(row, side: side, index: index, isLast: index == rows.count - 1)
            }
        }
        .background {
            if let drag, target(drag) == side, drag.side != side {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(0.12))
                    .padding(.horizontal, -Self.liftInset)
            }
        }
        .animation(.snappy(duration: 0.15), value: drag.map(target))
    }

    private static let showTitle = LocalizedStringResource("Show in Menu Bar", bundle: .batteryFeature)
    private static let availableTitle = LocalizedStringResource("Available", bundle: .batteryFeature)
    private static let liftInset: CGFloat = 6
    private static let removeTitle = LocalizedStringResource("Remove from Menu Bar", bundle: .batteryFeature)

    private func rowView(_ row: DeviceRowContent, side: TransferLists.Side, index: Int, isLast: Bool) -> some View {
        let isDragged = drag?.id == row.id
        return DeviceSettingsRow(row: row)
            .frame(height: Self.rowHeight)
            .overlay(alignment: .bottom) {
                if !isLast && !isDragged { Divider() }
            }
            .background {
                if isDragged {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .padding(.horizontal, -Self.liftInset)
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                }
            }
            .offset(y: isDragged ? drag?.offset ?? 0 : 0)
            .zIndex(isDragged ? 1 : 0)
            .transaction { if isDragged { $0.animation = nil } }
            .contentShape(.rect)
            .onContinuousHover { phase in
                switch phase {
                case .active: (drag == nil ? NSCursor.openHand : NSCursor.closedHand).set()
                case .ended: if drag == nil { NSCursor.arrow.set() }
                }
            }
            .gesture(dragGesture(row.id, side: side, index: index))
            .accessibilityActions {
                if side == .shown {
                    Button(String(localized: Self.removeTitle)) { devices.setChosen(false, row.id) }
                } else {
                    Button(String(localized: Self.showTitle)) { devices.setChosen(true, row.id) }
                }
            }
    }

    /// Where a row's centre sits, from the top of the lists.
    private func centre(side: TransferLists.Side, index: Int) -> CGFloat {
        let above = side == .shown ? 0 : shownHeight + Self.headerHeight
        let header = side == .shown ? Self.headerHeight : 0
        return above + header + (CGFloat(index) + 0.5) * Self.rowHeight
    }

    /// The upper list's height: its header and its rows (or its empty line).
    private var shownHeight: CGFloat {
        Self.headerHeight + CGFloat(max(shownRows.count, 1)) * Self.rowHeight
    }

    /// The list the dragged row would land in if released now.
    private func target(_ drag: Drag) -> TransferLists.Side {
        TransferLists.side(
            forDropAt: centre(side: drag.side, index: drag.index) + drag.offset, shownHeight: shownHeight,
            headerHeight: Self.headerHeight)
    }

    private func dragGesture(_ id: String, side: TransferLists.Side, index: Int) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if drag == nil { drag = Drag(id: id, side: side, index: index, offset: 0) }
                NSCursor.closedHand.set()
                drag?.offset = value.translation.height
            }
            .onEnded { _ in
                guard let finished = drag else { return }
                NSCursor.openHand.set()
                withAnimation(.snappy(duration: 0.2)) {
                    devices.setChosen(target(finished) == .shown, finished.id)
                    drag = nil
                }
            }
    }
}

/// A device's icon and name, its level or "Not Connected", and a drag handle.
private struct DeviceSettingsRow: View {
    let row: DeviceRowContent

    var body: some View {
        let isConnected = row.level != nil
        HStack(spacing: 8) {
            SidebarIcon(symbolName: row.symbolName, tint: .blue)
                .saturation(isConnected ? 1 : 0)
            Text(verbatim: row.name)
                .lineLimit(1)
                .foregroundStyle(isConnected ? .primary : .secondary)
            Spacer()
            if let level = row.level {
                Text(verbatim: Formatters.percent(level)).monospacedDigit().foregroundStyle(.secondary)
            } else {
                Text(LocalizedStringResource("Not Connected", bundle: .batteryFeature)).foregroundStyle(.secondary)
            }
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .opacity(isConnected ? 1 : 0.6)
        .accessibilityElement(children: .combine)
    }
}

/// "Highlight in red below" for every device, with its switch and threshold slider.
private struct DeviceWarningRow: View {
    let devices: DeviceBatteryModel
    let settings: SettingsStore

    @State private var isOn = false
    @State private var threshold = DeviceMenuBarItems.warningRule.defaultThreshold

    private static let id = DeviceMenuBarItems.warningSettingsID
    private static let rule = DeviceMenuBarItems.warningRule

    var body: some View {
        let title = Text(LocalizedStringResource("Highlight in red below", bundle: .batteryFeature))
        let value = Formatters.percent(threshold)
        LabeledContent {
            HStack(spacing: 10) {
                Slider(
                    value: $threshold, in: Self.rule.range, step: Self.rule.step, label: { title },
                    onEditingChanged: thresholdEditingChanged
                )
                .labelsHidden()
                .accessibilityValue(Text(verbatim: value))
                Text(verbatim: value)
                    .monospacedDigit()
                    .frame(minWidth: 44, alignment: .trailing)
                    .accessibilityHidden(true)
            }
            .disabled(!isOn)
        } label: {
            HStack(spacing: 10) {
                Toggle(isOn: $isOn) { title }
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .fixedSize()
                title.accessibilityHidden(true)
            }
        }
        .onAppear {
            isOn = settings.warningEnabled(itemID: Self.id, default: Self.rule.defaultEnabled)
            threshold = settings.warningThreshold(itemID: Self.id, rule: Self.rule)
        }
        .onChange(of: isOn) { _, newValue in
            guard newValue != settings.warningEnabled(itemID: Self.id, default: Self.rule.defaultEnabled) else {
                return
            }
            settings.setWarningEnabled(newValue, itemID: Self.id)
            devices.settingsDidChange()
        }
    }

    /// Saves the threshold and redraws the menu bar when the slider is let go.
    private func thresholdEditingChanged(_ isEditing: Bool) {
        guard !isEditing else { return }
        settings.setWarningThreshold(threshold, itemID: Self.id)
        devices.settingsDidChange()
    }
}
