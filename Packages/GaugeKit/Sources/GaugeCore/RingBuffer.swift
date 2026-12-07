/// A fixed-capacity buffer that discards the oldest element when full.
public struct RingBuffer<Element: Sendable>: Sendable {
    /// Maximum number of elements retained (always at least 1).
    public let capacity: Int
    private var storage: [Element] = []

    /// Creates an empty buffer; a `capacity` below 1 is clamped to 1.
    public init(capacity: Int) {
        self.capacity = max(1, capacity)
        storage.reserveCapacity(self.capacity)
    }

    /// Appends an element, dropping the oldest one if the buffer is full.
    public mutating func append(_ e: Element) {
        if storage.count == capacity {
            storage.removeFirst()
        }
        storage.append(e)
    }

    /// The retained elements, ordered oldest to newest.
    public var elements: [Element] { storage }

    /// The most recently appended element, if any.
    public var last: Element? { storage.last }

    /// The number of retained elements.
    public var count: Int { storage.count }
}
