import GaugeCore
import Testing

/// Pins which list a dragged row lands in: the boundary is the middle of the Available header.
@Suite struct TransferListsTests {
    @Test func dropInTheShownAreaStaysShown() {
        #expect(TransferLists.side(forDropAt: 50, shownHeight: 100, headerHeight: 28) == .shown)
    }

    @Test func dropBelowTheHeaderMiddleIsAvailable() {
        #expect(TransferLists.side(forDropAt: 120, shownHeight: 100, headerHeight: 28) == .available)
    }

    @Test func dropExactlyAtTheHeaderMiddleIsAvailable() {
        #expect(TransferLists.side(forDropAt: 114, shownHeight: 100, headerHeight: 28) == .available)
    }

    @Test func dropAboveTheListIsShown() {
        #expect(TransferLists.side(forDropAt: -40, shownHeight: 100, headerHeight: 28) == .shown)
    }
}
