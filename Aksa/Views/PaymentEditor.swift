import SwiftData
import SwiftUI

/// Adds a payment by hand, or fixes one. Choosing a category here teaches Aksa where that merchant
/// belongs.
struct PaymentEditor: View {
    /// Nil adds a new payment.
    let payment: Payment?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SpendingCategory.sortOrder) private var categories: [SpendingCategory]

    @State private var merchant: String
    @State private var amountText: String
    @State private var date: Date
    @State private var category: SpendingCategory?
    @State private var note: String
    /// The user picked the category themselves, so it is theirs to keep and to learn from.
    @State private var categoryChosen = false
    @State private var othersToMove: [Payment] = []
    @State private var askingAboutOthers = false
    @State private var failure: String?

    init(payment: Payment?) {
        self.payment = payment
        _merchant = State(initialValue: payment?.merchant ?? "")
        _amountText = State(initialValue: payment.map(Self.amountText) ?? "")
        _date = State(initialValue: payment?.date ?? .now)
        _category = State(initialValue: payment?.category)
        _note = State(initialValue: payment?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Merchant", text: $merchant)
                        .textInputAutocapitalization(.words)
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                    DatePicker("Date", selection: $date)
                }
                Section {
                    Picker("Category", selection: chosenCategory) {
                        Text("Uncategorized").tag(SpendingCategory?.none)
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.symbol).tag(SpendingCategory?.some(category))
                        }
                    }
                } footer: {
                    Text("Aksa remembers the category you choose for this merchant.")
                }
                Section {
                    TextField("Note", text: $note, axis: .vertical)
                }
            }
            .navigationTitle(payment == nil ? "New payment" : "Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(amount == nil)
                }
            }
            .onChange(of: merchant) {
                suggestCategory()
            }
            .confirmationDialog(othersQuestion, isPresented: $askingAboutOthers, titleVisibility: .visible) {
                Button("Move them") {
                    moveOthers()
                    dismiss()
                }
                Button("Leave them", role: .cancel) { dismiss() }
            }
            .alert("Could not save", isPresented: .constant(failure != nil)) {
                Button("OK") { failure = nil }
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private var amount: Decimal? {
        AmountParser.parse(amountText)
    }

    private var chosenCategory: Binding<SpendingCategory?> {
        Binding {
            category
        } set: { picked in
            category = picked
            categoryChosen = true
        }
    }

    private var othersQuestion: String {
        "Move \(othersToMove.count) other payments at \(merchant) to \(category.displayName) too?"
    }

    /// The text an amount is edited as. An amount the automation could not read starts empty.
    private static func amountText(of payment: Payment) -> String {
        payment.needsReview ? "" : "\(payment.amount)"
    }

    /// While a new payment's merchant is typed, shows the category Aksa would give it.
    private func suggestCategory() {
        guard payment == nil, !categoryChosen else { return }
        category = try? CategoryBook(context: modelContext).category(for: merchant)
    }

    private func save() {
        guard let amount else { return }
        let saved = payment ?? Payment(amount: amount, merchant: "", source: .manual)
        if payment == nil { modelContext.insert(saved) }
        saved.merchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.amount = amount
        saved.date = date
        saved.category = category
        saved.note = note
        saved.needsReview = false

        do {
            if categoryChosen {
                let book = CategoryBook(context: modelContext)
                try book.learn(merchant: saved.merchant, belongsTo: category)
                othersToMove = try book.otherPayments(like: saved)
            }
            try modelContext.save()
        } catch {
            failure = error.localizedDescription
            return
        }

        if othersToMove.isEmpty {
            dismiss()
        } else {
            askingAboutOthers = true
        }
    }

    private func moveOthers() {
        for other in othersToMove {
            other.category = category
        }
    }
}
