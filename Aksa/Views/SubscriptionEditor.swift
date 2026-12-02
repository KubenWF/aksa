import SwiftData
import SwiftUI

/// Adds a subscription, or changes, pauses or resumes one.
struct SubscriptionEditor: View {
    /// Nil adds a new subscription.
    let subscription: Subscription?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SpendingCategory.sortOrder) private var categories: [SpendingCategory]

    @State private var name: String
    @State private var priceText: String
    @State private var cycle: BillingCycle
    @State private var nextPayment: Date
    @State private var isActive: Bool
    @State private var category: SpendingCategory?
    @State private var failure: String?

    private let calendar = Calendar.current

    init(subscription: Subscription?) {
        self.subscription = subscription
        let price = subscription?.price ?? 0
        _name = State(initialValue: subscription?.name ?? "")
        _priceText = State(initialValue: price > 0 ? "\(price)" : "")
        _cycle = State(initialValue: subscription?.cycle ?? .monthly)
        _nextPayment = State(initialValue: subscription?.nextPayment ?? Calendar.current.startOfDay(for: .now))
        _isActive = State(initialValue: subscription?.isActive ?? true)
        _category = State(initialValue: subscription?.category)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("Price", text: $priceText)
                        .keyboardType(.decimalPad)
                    Picker("Paid", selection: $cycle) {
                        Text("Every month").tag(BillingCycle.monthly)
                        Text("Every year").tag(BillingCycle.yearly)
                    }
                    DatePicker("Next payment", selection: $nextPayment, in: earliestDate..., displayedComponents: .date)
                } footer: {
                    Footnote("To count a payment already made this month, choose its date.")
                }
                Section {
                    Picker("Category", selection: $category) {
                        Text("Uncategorized").tag(SpendingCategory?.none)
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.symbol).tag(SpendingCategory?.some(category))
                        }
                    }
                    if subscription != nil {
                        Toggle("Active", isOn: $isActive)
                    }
                }
            }
            .formOnPaper()
            .navigationTitle(subscription == nil ? "New subscription" : "Subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty || (price ?? 0) <= 0)
                }
            }
            .onAppear(perform: suggestCategory)
            .alert("Could not save", isPresented: .constant(failure != nil)) {
                Button("OK") { failure = nil }
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var price: Decimal? {
        AmountParser.parse(priceText)
    }

    /// This month's payments may be entered late. Earlier months stay as they were, except that a
    /// paused subscription's old date must stay within reach of the picker.
    private var earliestDate: Date {
        let monthStart = calendar.dateInterval(of: .month, for: .now)?.start ?? .now
        return min(monthStart, subscription?.nextPayment ?? monthStart)
    }

    private func suggestCategory() {
        guard subscription == nil, category == nil else { return }
        category = categories.first { $0.name == SeedCategories.subscriptionsName }
    }

    private func save() {
        guard let price else { return }
        let chosenDate = calendar.startOfDay(for: nextPayment)
        let saved = subscription
            ?? Subscription(name: trimmedName, price: price, cycle: cycle, firstPayment: chosenDate)
        if subscription == nil { modelContext.insert(saved) }

        let dateChanged = !calendar.isDate(chosenDate, inSameDayAs: saved.nextPayment)
        if dateChanged || saved.cycle != cycle {
            saved.anchor = chosenDate
            saved.nextPayment = chosenDate
        }
        saved.name = trimmedName
        saved.price = price
        saved.cycle = cycle
        saved.category = category
        if isActive && !saved.isActive {
            saved.resume(now: .now, calendar: calendar)
        } else {
            saved.isActive = isActive
        }

        do {
            try SubscriptionBook(context: modelContext).recordDue(now: .now)
            let all = try modelContext.fetch(FetchDescriptor<Subscription>())
            Task {
                await RenewalReminders.askPermission()
                RenewalReminders.reschedule(all)
            }
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
