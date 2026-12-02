import SwiftData
import SwiftUI

/// Every payment by day, newest first, with the ones whose amount needs fixing on top.
struct PaymentsView: View {
    @Query(sort: \Payment.date, order: .reverse) private var payments: [Payment]
    @Environment(\.modelContext) private var modelContext
    @State private var search = ""
    @State private var edited: Payment?

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Payments") {}
            searchField
            List {
                if !needingReview.isEmpty {
                    Section {
                        rows(needingReview)
                    } header: {
                        SectionLabel(title: "Needs a look").listHeaderInsets()
                    }
                }
                ForEach(days, id: \.day) { day in
                    Section {
                        rows(day.payments)
                    } header: {
                        DayHeader(day: day.day, total: day.payments.reduce(0) { $0 + $1.amount })
                            .listHeaderInsets()
                    }
                }
            }
            .listStyle(.plain)
            .onPaper()
            .scrollDismissesKeyboard(.immediately)
            .overlay {
                if payments.isEmpty {
                    EmptyNote("Nothing yet. Pay with Apple Pay, or add a payment with +.")
                } else if shown.isEmpty {
                    EmptyNote("Nothing matches \u{201C}\(search)\u{201D}.")
                }
            }
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .sheet(item: $edited) { payment in
            PaymentEditor(payment: payment)
        }
    }

    private var searchField: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("Search", text: $search)
                    .font(Theme.mono(14))
                    .autocorrectionDisabled()
                if !search.isEmpty {
                    Button("Clear search", systemImage: "xmark") { search = "" }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                }
            }
            Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, 8)
    }

    private func rows(_ payments: [Payment]) -> some View {
        ForEach(payments) { payment in
            Button {
                edited = payment
            } label: {
                PaymentRow(payment: payment)
            }
            .buttonStyle(.plain)
            .listRowBackground(Theme.paper)
            .listRowSeparatorTint(Theme.mist)
            .listRowInsets(EdgeInsets(top: 12, leading: Theme.margin, bottom: 12, trailing: Theme.margin))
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
            MoneyText(total)
        }
        .font(Theme.mono())
        .foregroundStyle(Theme.quiet)
        .textCase(nil)
    }
}

private struct PaymentRow: View {
    let payment: Payment

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: payment.category)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.grotesk(16))
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(Theme.mono())
                        .foregroundStyle(Theme.quiet)
                        .lineLimit(1)
                }
                if payment.needsReview {
                    Tag(text: "Amount not read: \(payment.rawAmount)")
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                MoneyText(payment.amount)
                    .font(Theme.mono(14))
                Text(payment.date, format: .dateTime.hour().minute())
                    .font(Theme.mono())
                    .foregroundStyle(Theme.quiet)
            }
        }
        .contentShape(Rectangle())
    }

    /// The merchant; without one, the comment; without either, the category.
    private var title: String {
        [payment.merchant, payment.note, payment.category.displayName].first { !$0.isEmpty } ?? ""
    }

    /// What the title does not already say.
    private var detail: String? {
        let parts = [payment.category.displayName, payment.note].filter { !$0.isEmpty && $0 != title }
        return parts.isEmpty ? nil : parts.joined(separator: " / ")
    }
}
