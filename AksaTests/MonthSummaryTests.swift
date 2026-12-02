import Foundation
import Testing
@testable import Aksa

struct MonthSummaryTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    static func entry(_ year: Int, _ month: Int, _ day: Int, _ amount: Decimal, _ category: String? = nil) -> SpendingEntry<String> {
        SpendingEntry(date: date(year, month, day), amount: amount, category: category)
    }

    static var entries: [SpendingEntry<String>] {
        [
            entry(2026, 10, 31, 500, "Rent"),
            entry(2026, 11, 1, 40, "Groceries"),
            entry(2026, 11, 1, 10, "Transport"),
            entry(2026, 11, 30, 25.50, "Groceries"),
            entry(2026, 11, 15, 5),
            entry(2026, 12, 1, 99, "Groceries"),
        ]
    }

    static var november: MonthSummary<String> {
        MonthSummary(entries: entries, monthOf: date(2026, 11, 10), calendar: calendar)
    }

    @Test func sumsOnlyTheMonthsPayments() {
        #expect(Self.november.spent == 80.50)
    }

    @Test func countsThePaymentsOnTheMonthsFirstAndLastMoments() {
        let edges = [
            SpendingEntry<String>(date: Self.date(2026, 11, 1, hour: 0), amount: 1, category: nil),
            SpendingEntry<String>(date: Self.date(2026, 12, 1, hour: 0).addingTimeInterval(-1), amount: 2, category: nil),
            SpendingEntry<String>(date: Self.date(2026, 12, 1, hour: 0), amount: 4, category: nil),
        ]
        #expect(MonthSummary(entries: edges, monthOf: Self.date(2026, 11, 10), calendar: Self.calendar).spent == 3)
    }

    @Test func listsCategoriesLargestFirstWithUncategorized() {
        #expect(Self.november.categories.map(\.category) == ["Groceries", "Transport", nil])
        #expect(Self.november.categories.map(\.spent) == [65.50, 10, 5])
        #expect(Self.november.spent(in: "Groceries") == 65.50)
        #expect(Self.november.spent(in: "Rent") == 0)
    }

    @Test func hasEveryDayOfTheMonth() {
        let days = Self.november.days
        #expect(days.count == 30)
        #expect(days[0].spent == 50)
        #expect(days[1].spent == 0)
        #expect(days[29].spent == 25.50)
    }

    @Test func anEmptyMonthSpendsNothing() {
        let january = MonthSummary(entries: Self.entries, monthOf: Self.date(2027, 1, 5), calendar: Self.calendar)
        #expect(january.spent == 0)
        #expect(january.categories.isEmpty)
        #expect(january.days.count == 31)
    }

    @Test func countsTheDaysLeftTodayIncluded() {
        #expect(Self.november.daysLeft(from: Self.date(2026, 11, 1), calendar: Self.calendar) == 30)
        #expect(Self.november.daysLeft(from: Self.date(2026, 11, 30), calendar: Self.calendar) == 1)
        #expect(Self.november.daysLeft(from: Self.date(2026, 12, 1), calendar: Self.calendar) == nil)
        #expect(Self.november.daysLeft(from: Self.date(2026, 10, 31), calendar: Self.calendar) == nil)
    }

    @Test func keepsTheBudgetLessSpendingOfEachFinishedMonth() {
        let finished = BudgetHistory.finishedMonths(
            entries: Self.entries, budget: 300, now: Self.date(2027, 1, 5), calendar: Self.calendar
        )
        #expect(finished.map(\.month) == [Self.date(2026, 12, 1, hour: 0), Self.date(2026, 11, 1, hour: 0), Self.date(2026, 10, 1, hour: 0)])
        #expect(finished.map(\.kept) == [201, 219.50, -200])
    }

    @Test func hasNoFinishedMonthsInTheFirstMonth() {
        let finished = BudgetHistory.finishedMonths(
            entries: Self.entries, budget: 300, now: Self.date(2026, 10, 31), calendar: Self.calendar
        )
        #expect(finished.isEmpty)
        #expect(BudgetHistory.finishedMonths(entries: [SpendingEntry<String>](), budget: 300, now: .now, calendar: Self.calendar).isEmpty)
    }
}
