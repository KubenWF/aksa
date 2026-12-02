import SwiftData
import SwiftUI

/// Every payment by day, newest first, with the ones whose amount needs fixing on top.
struct PaymentsView: View {
    @Query(sort: \Payment.date, order: .reverse) private var payments: [Payment]
    @Environment(\.modelContext) private var modelContext
    @State private var search = ""
    @State private var edited: Payment?
    @State private var addingPayment = false

    var body: some View {
        NavigationStack {
            List {
                if !needingReview.isEmpty {
                    Section("Needs a look") {
                        rows(needingReview)
                    }
                }
                ForEach(days, id: \.day) { day in
                    Section {
                        rows(day.payments)
                    } header: {
                        DayHeader(day: day.day, total: day.payments.reduce(0) { $0 + $1.amount })
                    }
                }
            }
            .overlay {
                if payments.isEmpty {
                    ContentUnavailableView(
                        "No payments yet",
                        systemImage: "creditcard",
                        description: Text("Pay with Apple Pay, or add a payment with +.")
                    )
                } else if shown.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("Payments")
            .searchable(text: $search, prompt: "Merchant, category or note")
            .toolbar {
                Button("Add payment", systemImage: "plus") { addingPayment = true }
            }
            .sheet(isPresented: $addingPayment) {
                PaymentEditor(payment: nil)
            }
            .sheet(item: $edited) { payment in
                PaymentEditor(payment: payment)
            }
        }
    }

    private func rows(_ payments: [Payment]) -> some View {
        ForEach(payments) { payment in
            Button {
                edited = payment
            } label: {
                PaymentRow(payment: payment)
            }
            .tint(.primary)
        }
        .onDelete { offsets in
            for index in offsets {
                modelContext.delete(payments[index])
            }
        }
    }

    private var shown: [Payment] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return payments }
        return payments.filter { payment in
            [payment.merchant, payment.note, payment.category.displayName]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    private var needingReview: [Payment] {
        shown.filter(\.needsReview)
    }

    private var days: [(day: Date, payments: [Payment])] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: shown.filter { !$0.needsReview }) { calendar.startOfDay(for: $0.date) }
        return byDay.keys.sorted(by: >).map { (day: $0, payments: byDay[$0] ?? []) }
    }
}

private struct DayHeader: View {
    let day: Date
    let total: Decimal

    var body: some View {
        HStack {
            Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
            Spacer()
            Text(total, format: .number.precision(.fractionLength(2)))
                .monospacedDigit()
        }
    }
}

private struct PaymentRow: View {
    let payment: Payment

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: payment.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(payment.merchant.isEmpty ? "Unknown merchant" : payment.merchant)
                Text(payment.category.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if payment.needsReview {
                    Label("Amount not read: \(payment.rawAmount)", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(payment.amount, format: .number.precision(.fractionLength(2)))
                    .monospacedDigit()
                Text(payment.date, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
