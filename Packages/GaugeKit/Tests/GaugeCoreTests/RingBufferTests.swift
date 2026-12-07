import Testing

@testable import GaugeCore

@Suite struct RingBufferTests {
    @Test func dropsOldest() {
        var b = RingBuffer<Int>(capacity: 3)
        [1, 2, 3, 4].forEach { b.append($0) }
        #expect(b.elements == [2, 3, 4])
        #expect(b.last == 4)
        #expect(b.count == 3)
    }

    @Test func clampsCapacity() {
        #expect(RingBuffer<Int>(capacity: 0).capacity == 1)
    }

    @Test func emptyBuffer() {
        let b = RingBuffer<Int>(capacity: 2)
        #expect(b.elements.isEmpty)
        #expect(b.last == nil)
        #expect(b.count == 0)
    }

    @Test func featureIDLiteral() {
        let id: FeatureID = "cpu"
        #expect(id.rawValue == "cpu")
        #expect(FeatureID(rawValue: "cpu") == id)
    }

    @Test func noPrivilegedOperationsUnavailable() {
        #expect(NoPrivilegedOperations().isAvailable == false)
    }
}
