import SwiftUI

/// How to make the Shortcuts automation that sends Apple Pay payments to Aksa.
struct SetupGuideView: View {
    private static let steps = [
        "Open the Shortcuts app and tap Automation at the bottom.",
        "Tap + (or New Automation) and choose Transaction. Some iOS versions call it Wallet.",
        "Choose your cards, then Run Immediately, then Next.",
        "Choose New Blank Automation and add the action Log Payment from Aksa.",
        "Tap Merchant, choose Shortcut Input, then tap it again and pick Merchant.",
        "Do the same for Amount, picking Amount, and for Card, picking Card or Pass.",
        "Pay once with Apple Pay and look in Payments.",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Apple Pay")
                    .headline(46)
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Tag(text: "\(index + 1)")
                        Text(step)
                    }
                }
                Footnote("Card payments without Apple Pay and most subscriptions do not reach the automation. Add those yourself.")
            }
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .navigationBarTitleDisplayMode(.inline)
    }
}
