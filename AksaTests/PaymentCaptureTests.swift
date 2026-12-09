import Foundation
import SwiftData
import Testing
@testable import Aksa

/// What the Apple Pay automation sends, saved against a real database held in memory.
@MainActor
struct PaymentCaptureTests {
    let container: ModelContainer
    let capture: PaymentCapture

    init() throws {
        container = try ModelContainer(
            for: Payment.self, SpendingCategory.self, MerchantRule.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        try CategoryBook(context: container.mainContext).seedIfEmpty()
        capture = PaymentCapture(context: container.mainContext)
    }

    @Test func savesAWholePayment() throws {
        let payment = try capture.save(merchant: " Biedronka ", amount: "12,34 zł", card: "Visa")
        #expect(payment.amount == Decimal(string: "12.34"))
        #expect(payment.merchant == "Biedronka")
        #expect(payment.cardName == "Visa")
        #expect(payment.category?.name == "Groceries")
        #expect(!payment.needsReview)
    }

    @Test func keepsAPaymentThatArrivesEmpty() throws {
        let payment = try capture.save(merchant: nil, amount: nil, card: nil)
        #expect(payment.needsReview)
        #expect(payment.merchant.isEmpty)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Payment>()) == 1)
    }

    @Test func keepsTheTextOfAnAmountItCannotRead() throws {
        let payment = try capture.save(merchant: "Merchant", amount: "Amount", card: nil)
        #expect(payment.needsReview)
        #expect(payment.rawAmount == "Amount")
    }
}
