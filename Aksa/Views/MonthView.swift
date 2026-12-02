import Charts
import SwiftData
import SwiftUI

/// One month against the budget: what is left, where it went, day by day, and what earlier months kept.
struct MonthView: View {
    let openSettings: () -> Void

    @Query private var payments: [Payment]
    @Query(sort: \SpendingCategory.sortOrder) private var categories: [SpendingCategory]
    @AppStorage(Preferences.budgetKey) private var budgetText = ""
    /// Any moment of the month shown.
    @State private var shownMonth = Date.now

    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BudgetCard(summary: summary, budget: budget, calendar: calendar, openSettings: openSettings)
                }
                Section("Day by day") {
                    DailyChart(days: summary.days)
                }
                Section("Categories") {
                    if categoryLines.isEmpty {
                        Text("Nothing spent this month.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(categoryLines, id: \.category) { line in
                        CategoryLine(category: line.category, spent: line.spent, budget: line.category?.monthlyBudget)
                    }
                }
                if let budget, !finishedMonths(budget: budget).isEmpty {
                    KeptSection(months: finishedMonths(budget: budget))
                }
            }
            .navigationTitle(summary.month.start.formatted(.dateTime.month(.wide).year()))
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Previous month", systemImage: "chevron.left") { step(by: -1) }
                    Button("Next month", systemImage: "chevron.right") { step(by: 1) }
                        .disabled(showsCurrentMonth)
                }
            }
        }
    }

    private var entries: [SpendingEntry<SpendingCategory>] {
        payments.map { SpendingEntry(date: $0.date, amount: $0.amount, category: $0.category) }
    }

    private var summary: MonthSummary<SpendingCategory> {
        MonthSummary(entries: entries, monthOf: shownMonth, calendar: calendar)
    }

    private var budget: Decimal? {
        AmountParser.parse(budgetText)
    }

    private var showsCurrentMonth: Bool {
        calendar.isDate(shownMonth, equalTo: .now, toGranularity: .month)
    }

    /// Categories with spending, largest first, then the budgeted ones nothing was spent in.
    private var categoryLines: [(category: SpendingCategory?, spent: Decimal)] {
        let spent = summary.categories.map { (category: $0.category, spent: $0.spent) }
        let untouched = categories
            .filter { $0.monthlyBudget != nil && summary.spent(in: $0) == 0 }
            .map { (category: SpendingCategory?.some($0), spent: Decimal.zero) }
        return spent + untouched
    }

    private func finishedMonths(budget: Decimal) -> [MonthKept] {
        BudgetHistory.finishedMonths(entries: entries, budget: budget, now: .now, calendar: calendar)
    }

    private func step(by months: Int) {
        shownMonth = calendar.date(byAdding: .month, value: months, to: shownMonth) ?? shownMonth
    }
}

private struct BudgetCard: View {
    let summary: MonthSummary<SpendingCategory>
    let budget: Decimal?
    let calendar: Calendar
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let budget {
                let left = budget - summary.spent
                Text(left >= 0 ? "Left" : "Over budget")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                MoneyText(abs(left))
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .foregroundStyle(left >= 0 ? Color.primary : Color.red)
                BudgetBar(spent: summary.spent, budget: budget)
                HStack(spacing: 4) {
                    MoneyText(summary.spent)
                    Text("spent of")
                    MoneyText(budget)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                if let daysLeft = summary.daysLeft(from: .now, calendar: calendar), daysLeft > 0, left > 0 {
                    HStack(spacing: 4) {
                        MoneyText(left / Decimal(daysLeft))
                        Text("a day for \(daysLeft) more days")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text("Spent")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                MoneyText(summary.spent)
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                Button("Set a monthly budget", action: openSettings)
            }
        }
        .padding(.vertical, 6)
    }
}

/// How much of a budget is used: fills left to right, red once over.
struct BudgetBar: View {
    let spent: Decimal
    let budget: Decimal

    var body: some View {
        ProgressView(value: fraction)
            .tint(spent > budget ? .red : .accentColor)
    }

    private var fraction: Double {
        guard budget > 0 else { return spent > 0 ? 1 : 0 }
        return min(1, max(0, Double(truncating: (spent / budget) as NSNumber)))
    }
}

private struct DailyChart: View {
    let days: [MonthSummary<SpendingCategory>.DayTotal]

    private static let height: CGFloat = 140

    var body: some View {
        Chart(days) { day in
            BarMark(
                x: .value("Day", day.day, unit: .day),
                y: .value("Spent", Double(truncating: day.spent as NSNumber))
            )
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day())
            }
        }
        .frame(height: Self.height)
        .padding(.vertical, 6)
    }
}

private struct CategoryLine: View {
    let category: SpendingCategory?
    let spent: Decimal
    let budget: Decimal?

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: category)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(category.displayName)
                    Spacer()
                    MoneyText(spent)
                }
                if let budget {
                    BudgetBar(spent: spent, budget: budget)
                    HStack(spacing: 4) {
                        MoneyText(abs(budget - spent))
                        Text(spent > budget ? "over" : "left of")
                        if spent <= budget { MoneyText(budget) }
                    }
                    .font(.caption)
                    .foregroundStyle(spent > budget ? Color.red : Color.secondary)
                }
            }
        }
    }
}

private struct KeptSection: View {
    let months: [MonthKept]

    private static let monthsShown = 6

    var body: some View {
        Section {
            HStack {
                Text("Kept so far")
                    .font(.headline)
                Spacer()
                amount(months.reduce(0) { $0 + $1.kept })
                    .font(.headline)
            }
            ForEach(months.prefix(Self.monthsShown)) { month in
                HStack {
                    Text(month.month, format: .dateTime.month(.wide).year())
                    Spacer()
                    amount(month.kept)
                }
            }
        } header: {
            Text("Kept under budget")
        } footer: {
            Text("Each finished month's budget minus what was spent, counted against today's budget.")
        }
    }

    private func amount(_ kept: Decimal) -> some View {
        MoneyText(kept)
            .foregroundStyle(kept >= 0 ? Color.green : Color.red)
    }
}
