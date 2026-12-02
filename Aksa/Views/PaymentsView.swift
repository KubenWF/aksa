import SwiftData
import SwiftUI

/// Every payment, newest first.
struct PaymentsView: View {
    @Query(sort: \Payment.date, order: .reverse) private var payments: [Payment]
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            List {
                ForEach(payments) { payment in
                    PaymentRow(payment: payment)
                }
                .onDelete(perform: delete)
            }
            .overlay {
                if payments.isEmpty {
                    ContentUnavailableView(
                        "No payments yet",
                        systemImage: "creditcard",
                        description: Text("Pay with Apple Pay, or run Log Payment in the Shortcuts app.")
                    )
                }
            }
            .navigationTitle("Payments")
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(payments[index])
        }
    }
}

private struct PaymentRow: View {
    let payment: Payment

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(payment.merchant.isEmpty ? "Unknown merchant" : payment.merchant)
                Text(payment.date, format: .dateTime.day().month().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if payment.needsReview {
                    Label("Amount not read: \(payment.rawAmount)", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Text(payment.amount, format: .number.precision(.fractionLength(2)))
                .monospacedDigit()
        }
    }
}
