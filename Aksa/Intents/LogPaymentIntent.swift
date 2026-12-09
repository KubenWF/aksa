import AppIntents
import SwiftData

/// The action the Shortcuts "Transaction" automation runs on each Apple Pay tap. It saves the
/// payment without opening the app.
struct LogPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Payment"
    static let description = IntentDescription("Saves a payment in Aksa.")
    static let openAppWhenRun = false

    /// Optional, as are the others: with Run Immediately, Shortcuts cannot ask for a missing
    /// required value and silently skips the action, so the payment would be lost.
    @Parameter(title: "Merchant")
    var merchant: String?

    /// Text, not a number: Shortcuts passes the transaction's amount with its currency sign.
    @Parameter(title: "Amount")
    var amount: String?

    @Parameter(title: "Card")
    var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant)") {
            \.$card
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try PaymentCapture(context: Store.container.mainContext).save(merchant: merchant, amount: amount, card: card)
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
