import SwiftUI
import Testing

@testable import GaugeUI

@Suite struct SettingsRowStackTests {
    private let standard = SettingsRowStack.standardInsets

    @Test func standardRowsPadContentAndKeepTheMinimumHeight() {
        // A label (16 pt) and a pop-up button (24 pt), 300 pt wide.
        let frames = SettingsRowStack.frames(
            contentSizes: [CGSize(width: 80, height: 16), CGSize(width: 276, height: 24)],
            insets: [nil, nil], width: 300)
        let minimum = SettingsRowStack.minimumRowHeight
        #expect(frames[0].row == CGRect(x: 0, y: 0, width: 300, height: minimum))
        // Content sits at the leading inset, centred vertically.
        #expect(frames[0].content == CGRect(x: standard.leading, y: (minimum - 16) / 2, width: 80, height: 16))
        let tall = 24 + standard.top + standard.bottom
        #expect(frames[1].row == CGRect(x: 0, y: minimum, width: 300, height: max(minimum, tall)))
    }

    @Test func customInsetsReplaceTheStandardPaddingAndMinimum() {
        let insets = EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)
        let frames = SettingsRowStack.frames(
            contentSizes: [CGSize(width: 272, height: 4)], insets: [insets], width: 300)
        #expect(frames[0].row == CGRect(x: 0, y: 0, width: 300, height: 32))
        #expect(frames[0].content == CGRect(x: 14, y: 14, width: 272, height: 4))
    }

    @Test func contentProposalLeavesRoomForTheInsets() {
        #expect(SettingsRowStack.contentWidth(rowWidth: 300, insets: nil) == 300 - standard.leading - standard.trailing)
        let wide = EdgeInsets(top: 0, leading: 200, bottom: 0, trailing: 200)
        #expect(SettingsRowStack.contentWidth(rowWidth: 300, insets: wide) == 0)
    }

    @Test func noRowsHaveNoFrames() {
        #expect(SettingsRowStack.frames(contentSizes: [], insets: [], width: 300).isEmpty)
    }

    @Test func hairlineIsOneDevicePixelOfTheWindowsScale() {
        #expect(SettingsRowStack.hairlineWidth(displayScale: 1) == 1)
        #expect(SettingsRowStack.hairlineWidth(displayScale: 2) == 0.5)
        // An unknown scale (0 before the view is in a window) draws a Retina hairline.
        #expect(SettingsRowStack.hairlineWidth(displayScale: 0) == 0.5)
    }
}
