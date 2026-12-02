import SwiftData

/// The one database, shared by the app's screens and by the Log Payment action, which runs while
/// the app is not on screen.
enum Store {
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(for: Payment.self, SpendingCategory.self, MerchantRule.self)
            try CategoryBook(context: ModelContext(container)).seedIfEmpty()
            return container
        } catch {
            fatalError("Aksa cannot open its database: \(error)")
        }
    }()
}
