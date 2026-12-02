import Foundation
import SwiftData

/// One payment: logged by the Shortcuts automation on an Apple Pay tap, or typed in by hand.
@Model
final class Payment {
    enum Source: String, Codable {
        case automatic
        case manual
        case subscription
    }

    var date: Date
    var amount: Decimal
    var merchant: String
    var cardName: String
    var source: Source
    var note: String
    /// Set when the automation's amount could not be read, so the payment is kept and shown for fixing.
    var needsReview: Bool
    /// What Shortcuts passed as the amount, kept so an unread amount can be fixed and the parser improved.
    var rawAmount: String
    /// Nil is "Uncategorized".
    var category: SpendingCategory?

    init(
        date: Date = .now,
        amount: Decimal,
        merchant: String,
        cardName: String = "",
        source: Source,
        note: String = "",
        needsReview: Bool = false,
        rawAmount: String = ""
    ) {
        self.date = date
        self.amount = amount
        self.merchant = merchant
        self.cardName = cardName
        self.source = source
        self.note = note
        self.needsReview = needsReview
        self.rawAmount = rawAmount
    }
}
