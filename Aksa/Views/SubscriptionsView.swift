import SwiftData
import SwiftUI

/// Every subscription by its next payment, with what they cost together.
struct SubscriptionsView: View {
    @Query(sort: \Subscription.nextPayment) private var subscriptions: [Subscription]
    @Environment(\.modelContext) private var modelContext
    @State private var edited: Subscription?
    @State private var adding = false

    private static let monthsInYear: Decimal = 12

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Subscriptions") {
                Button { adding = true } label: {
                    Text("Add").underlinedLink()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add subscription")
            }
            List {
                if !subscriptions.isEmpty {
                    costBlock
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Theme.paper)
                }
                rows("Active", subscriptions.filter(\.isActive))
                rows("Paused", subscriptions.filter { !$0.isActive })
            }
            .listStyle(.plain)
            .onPaper()
            .overlay {
                if subscriptions.isEmpty {
                    EmptyNote("None yet. Aksa counts each one and reminds you the day before it renews.")
                }
            }
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .sheet(isPresented: $adding) {
            SubscriptionEditor(subscription: nil)
        }
        .sheet(item: $edited) { subscription in
            SubscriptionEditor(subscription: subscription)
        }
    }

    private var costBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Tag(text: "A month", foreground: Theme.pink)
            MoneyText(monthlyCost)
                .headline(56)
            HStack(spacing: 6) {
                MoneyText(monthlyCost * Self.monthsInYear)
                Text("a year, yearly ones spread over months")
            }
            .font(Theme.mono())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.pink)
        .overlay { CropMarks().stroke(Theme.ink, lineWidth: Theme.hairline).padding(8) }
    }

    private var monthlyCost: Decimal {
        subscriptions.filter(\.isCounted).reduce(0) { $0 + $1.monthlyCost }
    }

    @ViewBuilder
    private func rows(_ title: String, _ shown: [Subscription]) -> some View {
        if !shown.isEmpty {
            Section {
                ForEach(shown) { subscription in
                    Button {
                        edited = subscription
                    } label: {
                        SubscriptionRow(subscription: subscription)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.paper)
                    .listRowSeparatorTint(Theme.mist)
                    .listRowInsets(EdgeInsets(top: 12, leading: Theme.margin, bottom: 12, trailing: Theme.margin))
                }
                .onDelete { offsets in
                    for index in offsets {
                        modelContext.delete(shown[index])
                    }
                    RenewalReminders.reschedule(subscriptions.filter { !$0.isDeleted })
                }
            } header: {
                SectionLabel(title: title).listHeaderInsets()
            }
        }
    }
}

private struct SubscriptionRow: View {
    let subscription: Subscription

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: subscription.category)
            VStack(alignment: .leading, spacing: 3) {
                Text(subscription.name)
                    .font(Theme.grotesk(16))
                if subscription.price == 0 {
                    Tag(text: "Set the price and date")
                } else if subscription.isActive {
                    Text("Next \(subscription.nextPayment.formatted(.dateTime.day().month().year()))")
                        .font(Theme.mono())
                        .foregroundStyle(Theme.quiet)
                }
            }
            Spacer()
            if subscription.price > 0 {
                VStack(alignment: .trailing, spacing: 3) {
                    MoneyText(subscription.price)
                        .font(Theme.mono(14))
                    Text(subscription.cycle == .monthly ? "a month" : "a year")
                        .font(Theme.mono())
                        .foregroundStyle(Theme.quiet)
                }
            }
        }
        .contentShape(Rectangle())
    }
}
