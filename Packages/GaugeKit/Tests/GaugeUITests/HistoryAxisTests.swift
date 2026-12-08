import Foundation
import GaugeCore
import Testing

@testable import GaugeUI

@Suite struct HistoryAxisTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "GMT") ?? .gmt
        return calendar
    }

    /// 8 December 2026, 19:05 GMT.
    private static let end = Date(timeIntervalSince1970: 1_796_756_700)

    private static func window(_ range: HistoryRange) -> ClosedRange<Date> {
        end.addingTimeInterval(-TimeInterval(range.retention))...end
    }

    @Test func valueTicksAreRoundNumbersAtMostFive() {
        #expect(HistoryAxis.valueTicks(in: 0...1) == [0, 0.5, 1])
        #expect(HistoryAxis.valueTicks(in: 0...100) == [0, 50, 100])
        #expect(HistoryAxis.valueTicks(in: 0...1e6) == [0, 5e5, 1e6])
        #expect(HistoryAxis.valueTicks(in: -4.2e6...4.2e6) == [-4e6, -2e6, 0, 2e6, 4e6])
        #expect(HistoryAxis.valueTicks(in: 0...87) == [0, 20, 40, 60, 80])
        // Never negative zero, which would be written "-0%".
        #expect(HistoryAxis.valueTicks(in: 0...1).first?.sign == .plus)
    }

    @Test func valueTicksOfAnEmptyOrBadDomainAreItsStart() {
        #expect(HistoryAxis.valueTicks(in: 3...3) == [3])
        #expect(HistoryAxis.valueTicks(in: 0...Double.infinity) == [0])
    }

    @Test func hourTicksFallOnQuarterHours() {
        let ticks = HistoryAxis.timeTicks(.hour, in: Self.window(.hour), calendar: Self.calendar)
        #expect(ticks.map { Self.calendar.component(.minute, from: $0) } == [15, 30, 45, 0])
        #expect(ticks == ticks.sorted())
        #expect(ticks.allSatisfy { Self.window(.hour).contains($0) })
    }

    @Test func dayTicksFallEverySixHours() {
        let ticks = HistoryAxis.timeTicks(.day, in: Self.window(.day), calendar: Self.calendar)
        #expect(ticks.map { Self.calendar.component(.hour, from: $0) } == [0, 6, 12, 18])
    }

    @Test func weekTicksFallOnEveryMidnight() {
        let ticks = HistoryAxis.timeTicks(.week, in: Self.window(.week), calendar: Self.calendar)
        #expect(ticks.map { Self.calendar.component(.day, from: $0) } == [2, 3, 4, 5, 6, 7, 8])
        #expect(ticks.allSatisfy { Self.calendar.component(.hour, from: $0) == 0 })
    }

    @Test func monthTicksFallEverySevenDaysBackFromTheLatestMidnight() {
        let ticks = HistoryAxis.timeTicks(.month, in: Self.window(.month), calendar: Self.calendar)
        #expect(ticks.map { Self.calendar.component(.day, from: $0) } == [10, 17, 24, 1, 8])
    }

    @Test func anEmptyWindowHasNoTimeTicks() {
        #expect(HistoryAxis.timeTicks(.hour, in: Self.end...Self.end, calendar: Self.calendar).isEmpty)
    }
}
