import SwiftData
import SwiftUI

struct RootView: View {
    enum Screen: String, CaseIterable {
        case month = "Month"
        case payments = "Payments"
        case subscriptions = "Subs"
        case settings = "Settings"
    }

    @State private var screen = Screen.month
    @State private var addingPayment = false
    @State private var typing = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $screen) {
            ForEach(Screen.allCases, id: \.self) { screen in
                content(of: screen)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(screen)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typing {
                MenuBar(screen: $screen, addPayment: { addingPayment = true })
            }
        }
        .background(Theme.paper)
        .tint(Theme.ink)
        .sheet(isPresented: $addingPayment) {
            PaymentEditor(payment: nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            typing = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            typing = false
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { catchUpOnSubscriptions() }
        }
    }

    @ViewBuilder
    private func content(of screen: Screen) -> some View {
        switch screen {
        case .month: MonthView(openSettings: { self.screen = .settings })
        case .payments: PaymentsView()
        case .subscriptions: SubscriptionsView()
        case .settings: SettingsView()
        }
    }

    /// Records the payments that came due while Aksa was closed. A failure is tried again the next
    /// time the app is opened.
    private func catchUpOnSubscriptions() {
        try? SubscriptionBook(context: modelContext).recordDue(now: .now)
        if let subscriptions = try? modelContext.fetch(FetchDescriptor<Subscription>()) {
            RenewalReminders.reschedule(subscriptions)
        }
    }
}

/// The four screens by name, and the button that adds a payment from any of them.
private struct MenuBar: View {
    @Binding var screen: RootView.Screen
    let addPayment: () -> Void

    private static let height: CGFloat = 52

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RootView.Screen.allCases, id: \.self) { choice in
                Button {
                    screen = choice
                } label: {
                    Text(choice.rawValue)
                        .font(Theme.grotesk(14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(choice == screen ? Theme.paper : Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.height)
                        .background(choice == screen ? Theme.ink : Theme.paper)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == screen ? .isSelected : [])
            }
            Button(action: addPayment) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 64, height: Self.height)
                    .background(Theme.pink)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add payment")
        }
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
        }
        .background(Theme.paper)
    }
}
