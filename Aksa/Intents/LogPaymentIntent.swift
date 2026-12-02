import AppIntents
import SwiftData

/// The action the Shortcuts "Transaction" automation runs on each Apple Pay tap. It saves the
/// payment without opening the app.
struct LogPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Payment"
    static let description = IntentDescription("Saves a payment in Aksa.")
    static let openAppWhenRun = false

    @Parameter(title: "Merchant")
    var merchant: String

    /// Text, not a number: Shortcuts passes the transaction's amount with its currency sign.
    @Parameter(title: "Amount")
    var amount: String

    @Parameter(title: "Card")
    var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant)") {
            \.$card
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let parsed = AmountParser.parse(amount)
        let payment = Payment(
            amount: parsed ?? 0,
            merchant: merchant.trimmingCharacters(in: .whitespacesAndNewlines),
            cardName: card ?? "",
            source: .automatic,
            needsReview: parsed == nil,
            rawAmount: amount
        )
        let context = Store.container.mainContext
        context.insert(payment)
        payment.category = try CategoryBook(context: context).category(for: payment.merchant)
        try context.save()
        return .result()
    }
}

/// Makes Log Payment show under Aksa in the Shortcuts app without any setup in the app.
struct AksaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogPaymentIntent(),
            phrases: ["Log a payment in \(.applicationName)"],
            shortTitle: "Log Payment",
            systemImageName: "creditcard"
        )
    }
}
