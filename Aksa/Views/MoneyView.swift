import SwiftUI

/// The month, the payments and the subscriptions, one at a time.
struct MoneyView: View {
    private enum Part: String, CaseIterable {
        case month = "Month"
        case payments = "Payments"
        case subscriptions = "Subs"
    }

    let openSettings: () -> Void

    @State private var part = Part.month

    var body: some View {
        VStack(spacing: 0) {
            BlockPicker(selection: $part, choices: Part.allCases, height: 40)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
                }
            switch part {
            case .month: MonthView(openSettings: openSettings)
            case .payments: PaymentsView()
            case .subscriptions: SubscriptionsView()
            }
        }
        .background(Theme.paper)
    }
}
