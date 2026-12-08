import GaugeCore
import GaugeUI
import SwiftUI

/// The Devices tile of the Battery dropdown: every connected Bluetooth device with a level.
struct BatteryDevicesTile: View {
    let devices: [DeviceBattery]

    var body: some View {
        Tile(title: LocalizedStringResource("Devices", bundle: .batteryFeature)) {
            ForEach(devices) { device in
                DeviceLevelRow(name: Text(verbatim: device.name), level: device.level)
            }
        }
    }
}
