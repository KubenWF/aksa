import Foundation
import SwiftData

/// A kind of spending: Groceries, Transport and so on. A payment without one is "Uncategorized".
@Model
final class SpendingCategory {
    var name: String
    /// An SF Symbol name.
    var symbol: String
    /// A `CategoryColor` raw value.
    var colorName: String
    var sortOrder: Int
    /// Words that mark a merchant as this category when no learned rule says otherwise.
    var keywords: [String]
    /// What the user means to spend here in a month, if they set it.
    var monthlyBudget: Decimal?

    @Relationship(deleteRule: .nullify, inverse: \Payment.category)
    var payments: [Payment] = []

    @Relationship(deleteRule: .cascade, inverse: \MerchantRule.category)
    var rules: [MerchantRule] = []

    @Relationship(deleteRule: .nullify, inverse: \Subscription.category)
    var subscriptions: [Subscription] = []

    init(name: String, symbol: String, colorName: String, sortOrder: Int, keywords: [String] = []) {
        self.name = name
        self.symbol = symbol
        self.colorName = colorName
        self.sortOrder = sortOrder
        self.keywords = keywords
    }
}

/// What the user taught by correcting a payment: this merchant belongs to this category.
@Model
final class MerchantRule {
    /// The merchant as `Categorizer.key(for:)` reduces it.
    @Attribute(.unique) var merchantKey: String
    var category: SpendingCategory?

    init(merchantKey: String, category: SpendingCategory) {
        self.merchantKey = merchantKey
        self.category = category
    }
}
