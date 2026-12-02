import Foundation

/// The settings kept outside the database, read in views with `@AppStorage`.
enum Preferences {
    /// An ISO currency code such as "PLN".
    static let currencyKey = "currencyCode"
    /// The overall monthly budget as typed; empty means none is set.
    static let budgetKey = "monthlyBudget"

    static var defaultCurrency: String {
        Locale.current.currency?.identifier ?? "USD"
    }
}
