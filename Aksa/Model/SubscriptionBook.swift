import Foundation
import SwiftData

/// Turns the subscriptions whose payment date has come into payments.
struct SubscriptionBook {
    let context: ModelContext
    var calendar = Calendar.current

    func recordDue(now: Date) throws {
        for subscription in try context.fetch(FetchDescriptor<Subscription>()) where subscription.isCounted {
            let renewal = subscription.renewal(calendar: calendar)
            while subscription.nextPayment <= now {
                let payment = Payment(
                    date: subscription.nextPayment,
                    amount: subscription.price,
                    merchant: subscription.name,
                    source: .subscription
                )
                context.insert(payment)
                payment.category = subscription.category
                subscription.nextPayment = renewal.next(after: subscription.nextPayment)
            }
        }
        try context.save()
    }
}
