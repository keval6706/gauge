/// The order of the menu bar items, left to right, as the user arranged it in Settings.
///
/// The saved order is a list of item ids. It may name items this Mac doesn't have, and
/// miss items added later; ``arrange(_:savedOrder:)`` copes with both.
public enum MenuBarOrder {
    /// `ids` in the saved order. Ids the saved order doesn't mention follow, in their
    /// original order; saved ids not in `ids`, and repeats, are ignored.
    public static func arrange(_ ids: [String], savedOrder: [String]) -> [String] {
        arrange(ids, id: { $0 }, savedOrder: savedOrder)
    }

    /// `elements` in the saved order of their ids, as ``arrange(_:savedOrder:)`` does.
    public static func arrange<Element>(
        _ elements: [Element], id: (Element) -> String, savedOrder: [String]
    ) -> [Element] {
        var rank: [String: Int] = [:]
        for savedID in savedOrder where rank[savedID] == nil {
            rank[savedID] = rank.count
        }
        let unranked = rank.count
        return elements.enumerated()
            .sorted { lhs, rhs in
                let left = rank[id(lhs.element)] ?? unranked
                let right = rank[id(rhs.element)] ?? unranked
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            .map(\.element)
    }

    /// `order` with `id` moved to where `target` is, as when a row is dragged onto
    /// another: moved down it lands after the target, moved up before it. Unchanged when
    /// either id is missing or they are the same.
    public static func moving(_ id: String, onto target: String, in order: [String]) -> [String] {
        guard id != target,
            let source = order.firstIndex(of: id),
            let destination = order.firstIndex(of: target)
        else { return order }
        var moved = order
        moved.remove(at: source)
        moved.insert(id, at: destination)
        return moved
    }
}
