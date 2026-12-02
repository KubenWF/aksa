import Foundation
import SwiftData
import Testing
@testable import Aksa

/// The category book against a real database, held in memory.
@MainActor
struct CategoryBookTests {
    let container: ModelContainer
    let context: ModelContext
    let book: CategoryBook

    init() throws {
        container = try ModelContainer(
            for: Payment.self, SpendingCategory.self, MerchantRule.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = container.mainContext
        book = CategoryBook(context: context)
        try book.seedIfEmpty()
    }

    func category(named name: String) throws -> SpendingCategory {
        try #require(try context.fetch(FetchDescriptor<SpendingCategory>()).first { $0.name == name })
    }

    func pay(at merchant: String) throws -> Payment {
        let payment = Payment(amount: 10, merchant: merchant, source: .automatic)
        context.insert(payment)
        payment.category = try book.category(for: merchant)
        return payment
    }

    @Test func seedsOnceOnly() throws {
        let seeded = try context.fetchCount(FetchDescriptor<SpendingCategory>())
        try book.seedIfEmpty()
        #expect(seeded == SeedCategories.all.count)
        #expect(try context.fetchCount(FetchDescriptor<SpendingCategory>()) == seeded)
    }

    @Test func sortsAKnownMerchant() throws {
        for shop in ["LIDL 1432", "Biedronka 88", "ŻABKA Z5512", "Rossmann 12", "ROSSMAN"] {
            #expect(try pay(at: shop).category?.name == "Groceries")
        }
        #expect(try pay(at: "Corner Shop").category == nil)
    }

    @Test func learnsFromACorrection() throws {
        let other = try category(named: "Other")
        try book.learn(merchant: "Corner Shop 12", belongsTo: other)
        #expect(try pay(at: "CORNER SHOP 98").category === other)
    }

    @Test func aSecondCorrectionReplacesTheFirst() throws {
        try book.learn(merchant: "Corner Shop", belongsTo: try category(named: "Other"))
        try book.learn(merchant: "Corner Shop", belongsTo: try category(named: "Groceries"))
        #expect(try pay(at: "Corner Shop").category?.name == "Groceries")
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 1)
    }

    @Test func choosingUncategorizedForgetsTheRule() throws {
        try book.learn(merchant: "Corner Shop", belongsTo: try category(named: "Other"))
        try book.learn(merchant: "Corner Shop", belongsTo: nil)
        #expect(try pay(at: "Corner Shop").category == nil)
    }

    @Test func findsTheMerchantsOtherPaymentsToMove() throws {
        let first = try pay(at: "Corner Shop 1")
        let second = try pay(at: "Corner Shop 2")
        _ = try pay(at: "LIDL")
        second.category = try category(named: "Other")
        #expect(try book.otherPayments(like: second) == [first])
    }
}
