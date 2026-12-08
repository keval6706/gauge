import Testing

@testable import GaugeCore

@Suite struct MenuBarOrderTests {
    private let items = ["cpu", "memory", "temperature", "network"]

    // MARK: Arranging

    @Test func withNoSavedOrderTheDefaultOrderIsKept() {
        #expect(MenuBarOrder.arrange(items, savedOrder: []) == items)
    }

    @Test func savedOrderIsFollowed() {
        let saved = ["network", "cpu", "temperature", "memory"]
        #expect(MenuBarOrder.arrange(items, savedOrder: saved) == saved)
    }

    /// An item added after the order was saved, such as a new feature, goes at the end.
    @Test func itemsMissingFromTheSavedOrderFollowInDefaultOrder() {
        let arranged = MenuBarOrder.arrange(items, savedOrder: ["temperature", "cpu"])
        #expect(arranged == ["temperature", "cpu", "memory", "network"])
    }

    /// Saved ids this Mac doesn't have (no battery on a desktop) are skipped, and so are repeats.
    @Test func unknownAndRepeatedSavedIDsAreIgnored() {
        let arranged = MenuBarOrder.arrange(
            items, savedOrder: ["battery", "network", "network", "cpu"])
        #expect(arranged == ["network", "cpu", "memory", "temperature"])
    }

    @Test func arrangesElementsByTheirID() {
        struct Row: Equatable {
            let id: String
        }
        let rows = items.map(Row.init)
        let arranged = MenuBarOrder.arrange(rows, id: \.id, savedOrder: ["network"])
        #expect(arranged.map(\.id) == ["network", "cpu", "memory", "temperature"])
    }

    // MARK: Moving

    /// Dragged down onto a row, the item lands just after it.
    @Test func movingDownPlacesTheItemAfterTheTarget() {
        let moved = MenuBarOrder.moving("cpu", onto: "temperature", in: items)
        #expect(moved == ["memory", "temperature", "cpu", "network"])
    }

    /// Dragged up onto a row, the item lands just before it.
    @Test func movingUpPlacesTheItemBeforeTheTarget() {
        let moved = MenuBarOrder.moving("network", onto: "memory", in: items)
        #expect(moved == ["cpu", "network", "memory", "temperature"])
    }

    @Test func movingOntoTheLastRowMakesItLast() {
        #expect(MenuBarOrder.moving("cpu", onto: "network", in: items) == ["memory", "temperature", "network", "cpu"])
    }

    @Test func movingOntoItselfOrAnUnknownIDChangesNothing() {
        #expect(MenuBarOrder.moving("cpu", onto: "cpu", in: items) == items)
        #expect(MenuBarOrder.moving("battery", onto: "cpu", in: items) == items)
        #expect(MenuBarOrder.moving("cpu", onto: "battery", in: items) == items)
    }
}
