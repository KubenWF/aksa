import Foundation
import SwiftData

/// Saves what the Apple Pay automation sends. Every value may be missing: some cards send no
/// merchant, and a field left unwired arrives empty. A payment is saved anyway, to be fixed by
/// hand, rather than lost.
struct PaymentCapture {
    let context: ModelContext

    @discardableResult
    func save(merchant: String?, amount: String?, card: String?, now: Date = .now) throws -> Payment {
        let rawAmount = amount ?? ""
        let parsed = AmountParser.parse(rawAmount)
        let payment = Payment(
            date: now,
            amount: parsed ?? 0,
            merchant: (merchant ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            cardName: card ?? "",
            source: .automatic,
            needsReview: parsed == nil,
            rawAmount: rawAmount
        )
        context.insert(payment)
        payment.category = try CategoryBook(context: context).category(for: payment.merchant)
        try context.save()
        return payment
    }
}
