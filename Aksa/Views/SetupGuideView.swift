import SwiftUI

/// How to make the Shortcuts automation that sends Apple Pay payments to Aksa.
struct SetupGuideView: View {
    private static let steps = [
        "In Shortcuts, make a shortcut that starts When Any Card is tapped, with Automation on and Notify off. Before iOS 27: Automation, +, Transaction (or Wallet), Run Immediately.",
        "Add the action Log Payment from Aksa. If an older one is there, delete it and add it again.",
        "Tap Amount without typing, tap Select Variable, then Shortcut Input. Tap the new bubble and pick Amount.",
        "Do the same for Merchant, picking Merchant. Leave Card empty.",
        "Tapping a bubble must open a list. If the keyboard opens, it holds typed text: delete it and repeat.",
        "Pay in a shop with Apple Pay and look in Payments. Running the shortcut by hand sends no payment.",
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
