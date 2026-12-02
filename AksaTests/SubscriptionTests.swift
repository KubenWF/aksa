import Foundation
import SwiftData
import Testing
@testable import Aksa

@MainActor
struct SubscriptionTests {
    let container: ModelContainer
    let context: ModelContext
    let calendar: Calendar
    let book: SubscriptionBook

    init() throws {
        container = try ModelContainer(
            for: Payment.self, SpendingCategory.self, MerchantRule.self, Subscription.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = container.mainContext
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        calendar = utc
        book = SubscriptionBook(context: context, calendar: utc)
    }

    func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func month(_ year: Int, _ month: Int) -> DateInterval {
        calendar.dateInterval(of: .month, for: date(year, month, 1))!
    }

    func subscribe(_ price: Decimal = 20, _ cycle: BillingCycle = .monthly, from first: Date) -> Subscription {
        let subscription = Subscription(name: "Music", price: price, cycle: cycle, firstPayment: first)
        context.insert(subscription)
        return subscription
    }

    func payments() throws -> [Payment] {
        try context.fetch(FetchDescriptor<Payment>(sortBy: [SortDescriptor(\.date)]))
    }

    @Test func keepsTheThirtyFirstThroughShortMonths() {
        let renewal = Renewal(anchor: date(2027, 1, 31), cycle: .monthly, calendar: calendar)
        let dates = renewal.dates(from: date(2027, 1, 31), before: date(2027, 5, 1))
        #expect(dates == [date(2027, 1, 31), date(2027, 2, 28), date(2027, 3, 31), date(2027, 4, 30)])
    }

    @Test func aLeapDayRenewsOnTheLastOfFebruary() {
        let renewal = Renewal(anchor: date(2028, 2, 29), cycle: .yearly, calendar: calendar)
        #expect(renewal.next(after: date(2028, 2, 29)) == date(2029, 2, 28))
    }

    @Test func recordsEachDuePaymentOnce() throws {
        let subscription = subscribe(from: date(2026, 12, 5))
        try book.recordDue(now: date(2026, 12, 4))
        #expect(try payments().isEmpty)
        try book.recordDue(now: date(2027, 1, 5))
        try book.recordDue(now: date(2027, 1, 5))
        #expect(try payments().map(\.date) == [date(2026, 12, 5), date(2027, 1, 5)])
        #expect(try payments().allSatisfy { $0.source == .subscription && $0.amount == 20 })
        #expect(subscription.nextPayment == date(2027, 2, 5))
    }

    @Test func aPriceChangeLeavesWhatWasPaid() throws {
        let subscription = subscribe(from: date(2026, 12, 5))
        try book.recordDue(now: date(2026, 12, 6))
        subscription.price = 30
        try book.recordDue(now: date(2027, 1, 6))
        #expect(try payments().map(\.amount) == [20, 30])
    }

    @Test func recordsNothingWhilePausedOrUnpriced() throws {
        subscribe(from: date(2026, 12, 5)).isActive = false
        _ = subscribe(0, from: date(2026, 12, 5))
        try book.recordDue(now: date(2027, 3, 1))
        #expect(try payments().isEmpty)
    }

    @Test func resumingDoesNotChargeThePausedTime() throws {
        let subscription = subscribe(from: date(2026, 12, 5))
        subscription.isActive = false
        subscription.resume(now: date(2027, 3, 5), calendar: calendar)
        #expect(subscription.nextPayment == date(2027, 3, 5))
        try book.recordDue(now: date(2027, 3, 5))
        #expect(try payments().map(\.date) == [date(2027, 3, 5)])
    }

    @Test func countsWhatIsStillDueInAMonth() throws {
        let subscription = subscribe(from: date(2026, 12, 5))
        #expect(subscription.stillDue(in: month(2026, 12), calendar: calendar) == 20)
        try book.recordDue(now: date(2026, 12, 5))
        #expect(subscription.stillDue(in: month(2026, 12), calendar: calendar) == 0)
    }

    @Test func aYearlyOneIsDueOnlyInItsMonth() {
        let subscription = subscribe(120, .yearly, from: date(2027, 2, 10))
        #expect(subscription.stillDue(in: month(2027, 1), calendar: calendar) == 0)
        #expect(subscription.stillDue(in: month(2027, 2), calendar: calendar) == 120)
        #expect(subscription.monthlyCost == 10)
    }
}
