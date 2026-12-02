import Foundation
import SwiftData

/// The categories and merchant rules as the database holds them: looks a merchant up, and learns
/// from the user's corrections.
struct CategoryBook {
    let context: ModelContext

    func category(for merchant: String) throws -> SpendingCategory? {
        let rules = try context.fetch(FetchDescriptor<MerchantRule>())
        let categories = try context.fetch(FetchDescriptor<SpendingCategory>())
        var learned: [String: SpendingCategory] = [:]
        for rule in rules {
            if let category = rule.category { learned[rule.merchantKey] = category }
        }
        return Categorizer.category(
            for: merchant,
            rules: learned,
            keywords: categories.map { (category: $0, words: $0.keywords) }
        )
    }

    /// Remembers the user's choice for this merchant. Choosing "Uncategorized" forgets it.
    func learn(merchant: String, belongsTo category: SpendingCategory?) throws {
        let merchantKey = Categorizer.key(for: merchant)
        guard !merchantKey.isEmpty else { return }
        let existing = try context.fetch(
            FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.merchantKey == merchantKey })
        ).first

        switch (existing, category) {
        case let (rule?, category?):
            rule.category = category
        case let (nil, category?):
            context.insert(MerchantRule(merchantKey: merchantKey, category: category))
        case let (rule?, nil):
            context.delete(rule)
        case (nil, nil):
            break
        }
    }

    /// The same merchant's other payments that sit in a different category.
    func otherPayments(like payment: Payment) throws -> [Payment] {
        let merchantKey = Categorizer.key(for: payment.merchant)
        guard !merchantKey.isEmpty else { return [] }
        return try context.fetch(FetchDescriptor<Payment>()).filter { other in
            other !== payment
                && other.category !== payment.category
                && Categorizer.key(for: other.merchant) == merchantKey
        }
    }

    /// Gives a database from before subscriptions existed their category.
    func addSubscriptionsCategory() throws {
        let existing = try context.fetch(FetchDescriptor<SpendingCategory>())
        let name = SeedCategories.subscriptionsName
        guard !existing.contains(where: { $0.name == name }),
              let seed = SeedCategories.all.first(where: { $0.name == name })
        else { return }
        let lastSortOrder = existing.map(\.sortOrder).max() ?? -1
        context.insert(SeedCategories.make(seed, sortOrder: lastSortOrder + 1))
        try context.save()
    }

    /// Fills a new database with the starting categories and sorts the payments already there.
    func seedIfEmpty() throws {
        guard try context.fetchCount(FetchDescriptor<SpendingCategory>()) == 0 else { return }
        for category in SeedCategories.make() {
            context.insert(category)
        }
        for payment in try context.fetch(FetchDescriptor<Payment>()) where payment.category == nil {
            payment.category = try category(for: payment.merchant)
        }
        try context.save()
    }
}
