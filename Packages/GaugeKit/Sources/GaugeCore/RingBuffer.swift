import DequeModule

/// A fixed-capacity buffer that discards the oldest element when full.
public struct RingBuffer<Element: Sendable>: Sendable {
    /// Maximum number of elements retained (always at least 1).
    public let capacity: Int
    private var storage: Deque<Element>

    /// Creates an empty buffer; a `capacity` below 1 is clamped to 1.
    public init(capacity: Int) {
        let clamped = max(1, capacity)
        self.capacity = clamped
        self.storage = Deque(minimumCapacity: clamped)
    }

    /// Appends an element, dropping the oldest one if the buffer is full.
    public mutating func append(_ element: Element) {
        storage.append(element)
        if storage.count > capacity {
            storage.removeFirst()
        }
    }

    /// The retained elements, ordered oldest to newest.
    public var elements: [Element] { Array(storage) }

    /// The most recently appended element, if any.
    public var last: Element? { storage.last }

    /// The number of retained elements.
    public var count: Int { storage.count }
}
