import AppKit
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct SettingsPickerTests {
    private func row() -> some View {
        SettingsPicker(selection: .constant(2)) {
            Text(verbatim: "1 second").tag(1)
            Text(verbatim: "2 seconds").tag(2)
        } label: {
            Text(verbatim: "Update interval")
        }
    }

    @Test func labelAndPopUpShareOneLine() {
        let size = NSHostingView(rootView: row()).fittingSize
        // One pop-up button tall, not a label stacked above the control.
        #expect(size.height > 0)
        #expect(size.height < 30)
    }

    @Test func popUpKeepsItsOwnWidthInAWideRow() {
        let narrow = NSHostingView(rootView: row()).fittingSize.width
        let wide = NSHostingView(rootView: row().frame(width: 500)).fittingSize.width
        #expect(narrow < 500)
        #expect(wide == 500)
    }
}
