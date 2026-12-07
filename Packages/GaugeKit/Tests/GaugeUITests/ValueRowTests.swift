import AppKit
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct ValueRowTests {
    @Test func valueRowShowsDashForNil() {
        #expect(ValueRow.displayText(nil) == "—")
        #expect(ValueRow.displayText("16 GB") == "16 GB")
    }

    @Test func bothInitialisersRender() {
        let rows: [ValueRow] = [
            ValueRow(label: LocalizedStringResource("Used"), value: "8 GB"),
            ValueRow(label: "Rate", value: nil),
        ]
        for row in rows {
            #expect(NSHostingView(rootView: row).fittingSize.width > 0)
        }
    }
}
