import Foundation
import SwiftData
import Testing
@testable import Aksa

struct CSVTests {
    @Test func comesBackAsItWas() {
        let rows = [["plain", "a,b", "say \"hi\""], ["two\nlines", "", "żółć €"], ["", "", ""]]
        #expect(CSV.decode(CSV.encode(rows)) == rows)
    }

    @Test(arguments: ["a,b\r\nc,d\r\n", "a,b\nc,d", "\u{FEFF}a,b\r\n\r\nc,d"])
    func readsEitherLineEnding(text: String) {
        #expect(CSV.decode(text) == [["a", "b"], ["c", "d"]])
    }

    @Test func refusesAnOpenQuote() {
        #expect(CSV.decode("a,\"b") == nil)
    }
}

@MainActor
struct BackupTests {
    let container: ModelContainer
    let context: ModelContext
    let defaults: UserDefaults
    let backup: Backup

    init() throws {
        (container, context) = try Self.database()
        defaults = Self.emptyDefaults()
        backup = Backup(context: context, defaults: defaults)
    }

    static func database() throws -> (ModelContainer, ModelContext) {
        let container = try ModelContainer(
            for: Payment.self, SpendingCategory.self, MerchantRule.self, Subscription.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        try CategoryBook(context: container.mainContext).seedIfEmpty()
        return (container, container.mainContext)
    }

    static func emptyDefaults() -> UserDefaults {
        UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")!
    }

    func category(_ name: String, in context: ModelContext) throws -> SpendingCategory {
        try #require(try context.fetch(FetchDescriptor<SpendingCategory>()).first { $0.name == name })
    }

    /// One of everything, with the awkward characters.
    func fill() throws {
        defaults.set("PLN", forKey: Preferences.currencyKey)
        defaults.set("3000,50", forKey: Preferences.budgetKey)
        let groceries = try category("Groceries", in: context)
        groceries.monthlyBudget = 800.25
        let pets = SpendingCategory(name: "Pets, \"all\"", symbol: "pawprint", colorName: "mint", sortOrder: 20)
        context.insert(pets)
        context.insert(MerchantRule(merchantKey: "corner shop", category: pets))
        let payment = Payment(
            date: Date(timeIntervalSince1970: 1_790_000_000.75), amount: Decimal(string: "186.40")!,
            merchant: "Lidl", cardName: "Visa", source: .automatic, note: "milk,\nbread", rawAmount: "186,40 zł"
        )
        context.insert(payment)
        payment.category = groceries
        context.insert(Payment(amount: 0, merchant: "", source: .manual, needsReview: true))
        let music = Subscription(name: "Music", price: 30.99, cycle: .yearly, firstPayment: Date(timeIntervalSince1970: 1_780_000_000))
        context.insert(music)
        music.nextPayment = Date(timeIntervalSince1970: 1_811_536_000)
        music.isActive = false
        music.category = pets
        try context.save()
    }

    @Test func restoresEverythingIntoANewInstall() throws {
        try fill()
        let text = try backup.export()
        let (newContainer, newContext) = try Self.database()
        let newDefaults = Self.emptyDefaults()
        let restored = try Backup(context: newContext, defaults: newDefaults).restore(text)

        #expect(restored == Backup.Restored(payments: 2, subscriptions: 1))
        #expect(newDefaults.string(forKey: Preferences.budgetKey) == "3000,50")
        #expect(newDefaults.string(forKey: Preferences.currencyKey) == "PLN")
        #expect(try category("Groceries", in: newContext).monthlyBudget == Decimal(string: "800.25"))
        #expect(try category("Groceries", in: newContext).keywords == category("Groceries", in: context).keywords)
        #expect(try newContext.fetchCount(FetchDescriptor<SpendingCategory>()) == SeedCategories.all.count + 1)

        let payment = try #require(try newContext.fetch(FetchDescriptor<Payment>()).first { $0.merchant == "Lidl" })
        #expect(payment.amount == Decimal(string: "186.40"))
        #expect(payment.note == "milk,\nbread")
        #expect(payment.category?.name == "Groceries")
        #expect(payment.date == Date(timeIntervalSince1970: 1_790_000_000))

        let music = try #require(try newContext.fetch(FetchDescriptor<Subscription>()).first)
        #expect(music.cycle == .yearly && !music.isActive && music.price == Decimal(string: "30.99"))
        #expect(music.nextPayment == Date(timeIntervalSince1970: 1_811_536_000))
        #expect(music.category?.name == "Pets, \"all\"")
        #expect(try CategoryBook(context: newContext).category(for: "Corner Shop 4")?.name == "Pets, \"all\"")
        _ = newContainer
    }

    @Test func restoringTwiceAddsNothing() throws {
        try fill()
        let restored = try backup.restore(try backup.export())
        #expect(restored == Backup.Restored())
        #expect(try context.fetchCount(FetchDescriptor<Payment>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 1)
    }

    @Test func aBadRowChangesNothing() throws {
        try fill()
        let text = try backup.export().replacingOccurrences(of: "186.4,", with: "lots,")
        let (newContainer, newContext) = try Self.database()
        #expect(throws: Backup.Failure.self) {
            try Backup(context: newContext, defaults: Self.emptyDefaults()).restore(text)
        }
        #expect(try newContext.fetchCount(FetchDescriptor<Payment>()) == 0)
        #expect(try newContext.fetchCount(FetchDescriptor<SpendingCategory>()) == SeedCategories.all.count)
        #expect(try category("Groceries", in: newContext).monthlyBudget == nil)
        _ = newContainer
    }

    @Test(arguments: ["", "hello", "date,amount\n2026-12-02,5\n"])
    func refusesAnotherFile(text: String) {
        #expect(throws: Backup.Failure.notABackup) { try backup.restore(text) }
    }
}
