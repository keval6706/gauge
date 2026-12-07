import GaugeUI
import SwiftUI

/// The This Session tile: bytes moved since the app launched, while sampling.
struct NetworkSessionTile: View {
    let received: UInt64
    let sent: UInt64

    var body: some View {
        Tile(title: LocalizedStringResource("This Session", bundle: .networkFeature)) {
            ValueRow(
                label: LocalizedStringResource("Downloaded", bundle: .networkFeature), value: RateFormat.total(received)
            )
            ValueRow(label: LocalizedStringResource("Uploaded", bundle: .networkFeature), value: RateFormat.total(sent))
        }
    }
}
