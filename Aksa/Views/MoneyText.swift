import SwiftUI

/// An amount in the currency chosen in Settings.
struct MoneyText: View {
    let amount: Decimal
    @AppStorage(Preferences.currencyKey) private var currencyCode = Preferences.defaultCurrency

    init(_ amount: Decimal) {
        self.amount = amount
    }

    var body: some View {
        Text(amount, format: .currency(code: currencyCode))
            .monospacedDigit()
    }
}
