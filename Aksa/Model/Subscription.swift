import Foundation
import SwiftData

/// Something paid for every month or year. When a payment date comes, `SubscriptionBook` records it
/// as a payment, so a later price change or pause leaves what was already paid alone.
@Model
final class Subscription {
    var name: String
    /// Zero until the user sets it; nothing is counted before that.
    var price: Decimal
    var cycle: BillingCycle
    /// A payment date, as the user gave it. The others are counted from it.
    var anchor: Date
    /// The next payment date not recorded yet.
    var nextPayment: Date
    var isActive: Bool
    var category: SpendingCategory?

    init(name: String, price: Decimal, cycle: BillingCycle, firstPayment: Date, category: SpendingCategory? = nil) {
        self.name = name
        self.price = price
        self.cycle = cycle
        self.anchor = firstPayment
        self.nextPayment = firstPayment
        self.isActive = true
        self.category = category
    }

    var isCounted: Bool { isActive && price > 0 }

    var monthlyCost: Decimal {
        switch cycle {
        case .monthly: price
        case .yearly: price / 12
        }
    }

    func renewal(calendar: Calendar) -> Renewal {
        Renewal(anchor: anchor, cycle: cycle, calendar: calendar)
    }

    /// What is still to be paid in `interval`, beyond the payments already recorded.
    func stillDue(in interval: DateInterval, calendar: Calendar) -> Decimal {
        guard isCounted else { return 0 }
        let dates = renewal(calendar: calendar).dates(from: nextPayment, before: interval.end)
        return price * Decimal(dates.filter { $0 >= interval.start }.count)
    }

    /// Restarts a paused subscription at its next date, so the paused time is not charged.
    func resume(now: Date, calendar: Calendar) {
        isActive = true
        let today = calendar.startOfDay(for: now)
        if nextPayment < today {
            nextPayment = renewal(calendar: calendar).next(after: today.addingTimeInterval(-1))
        }
    }
}
