/// Two stacked lists a row is dragged between, such as Show in Menu Bar above Available.
public enum TransferLists {
    /// Which of the two lists.
    public enum Side: Sendable, Equatable {
        case shown, available
    }

    /// The list a row dropped at `position` lands in. `position` is measured from the top
    /// of the upper list, which is `shownHeight` tall; the lower list's header,
    /// `headerHeight` tall, follows it, and the boundary is that header's middle.
    public static func side(forDropAt position: Double, shownHeight: Double, headerHeight: Double) -> Side {
        position < shownHeight + headerHeight / 2 ? .shown : .available
    }
}
