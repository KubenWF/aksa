import SwiftData
import SwiftUI

/// Adds a payment by hand from an amount, a category and, if wanted, a comment. Editing one also
/// shows its date, and its merchant when it has one: choosing a category then teaches Aksa where
/// that merchant belongs.
struct PaymentEditor: View {
    /// Nil adds a new payment.
    let payment: Payment?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SpendingCategory.sortOrder) private var categories: [SpendingCategory]
    @AppStorage(Preferences.currencyKey) private var currencyCode = Preferences.defaultCurrency
    @FocusState private var amountFocused: Bool

    @State private var merchant: String
    @State private var amountText: String
    @State private var date: Date
    @State private var category: SpendingCategory?
    @State private var note: String
    /// The user picked the category themselves, so Aksa learns from it.
    @State private var categoryChosen = false
    @State private var othersToMove: [Payment] = []
    @State private var askingAboutOthers = false
    @State private var failure: String?

    private static let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    init(payment: Payment?) {
        self.payment = payment
        _merchant = State(initialValue: payment?.merchant ?? "")
        _amountText = State(initialValue: payment.map(Self.amountText) ?? "")
        _date = State(initialValue: payment?.date ?? .now)
        _category = State(initialValue: payment?.category)
        _note = State(initialValue: payment?.note ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    Tag(text: payment == nil ? "New payment" : "Payment")
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .font(Theme.grotesk(16))
                }
                amountField
                if let payment, !payment.merchant.isEmpty {
                    field("Merchant") {
                        TextField("Merchant", text: $merchant)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(title: "Category")
                    categoryGrid
                }
                field("Comment, optional") {
                    TextField("", text: $note, axis: .vertical)
                        .accessibilityLabel("Comment, optional")
                }
                if payment != nil {
                    field("Date") {
                        DatePicker("Date", selection: $date)
                            .labelsHidden()
                    }
                }
            }
            .padding(Theme.margin)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(payment == nil ? "Add payment" : "Save", action: save)
                .buttonStyle(BlockButtonStyle())
                .disabled(!canSave)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .tint(Theme.ink)
        .onAppear {
            if payment == nil { amountFocused = true }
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

    private var amountField: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            TextField("0", text: $amountText)
                .keyboardType(.decimalPad)
                .focused($amountFocused)
                .headline(72)
                .accessibilityLabel("Amount")
            Text(currencyCode)
                .font(Theme.mono(14))
        }
        .padding(16)
        .background(Theme.pink)
        .overlay { CropMarks().stroke(Theme.ink, lineWidth: Theme.hairline).padding(6) }
    }

    private var categoryGrid: some View {
        LazyVGrid(columns: Self.columns, spacing: 8) {
            ForEach(categories) { choice in
                Button {
                    category = choice
                    categoryChosen = true
                    amountFocused = false
                } label: {
                    CategoryChoice(category: choice, isChosen: choice === category)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice === category ? .isSelected : [])
            }
        }
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.mono())
                .foregroundStyle(Theme.quiet)
            content()
            Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
        }
    }

    private var amount: Decimal? {
        AmountParser.parse(amountText)
    }

    private var canSave: Bool {
        guard let amount, amount > 0 else { return false }
        return payment != nil || category != nil
    }

    private var othersQuestion: String {
        "Move \(othersToMove.count) other payments at \(merchant) to \(category.displayName) too?"
    }

    /// The text an amount is edited as. An amount the automation could not read starts empty.
    private static func amountText(of payment: Payment) -> String {
        payment.needsReview ? "" : "\(payment.amount)"
    }

    private func save() {
        guard let amount else { return }
        let saved = payment ?? Payment(amount: amount, merchant: "", source: .manual)
        if payment == nil { modelContext.insert(saved) }
        saved.merchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.amount = amount
        saved.date = date
        saved.category = category
        saved.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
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

private struct CategoryChoice: View {
    let category: SpendingCategory
    let isChosen: Bool

    var body: some View {
        HStack(spacing: 10) {
            CategoryBadge(category: category)
            Text(category.name)
                .font(Theme.grotesk(15))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(6)
        .foregroundStyle(isChosen ? Theme.paper : Theme.ink)
        .background(isChosen ? Theme.ink : Theme.paper)
        .border(Theme.ink, width: Theme.hairline)
        .contentShape(Rectangle())
    }
}
