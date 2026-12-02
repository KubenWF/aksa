import Charts
import SwiftData
import SwiftUI

/// One month against the budget: what is left, where it went, day by day, and what earlier months kept.
struct MonthView: View {
    let openSettings: () -> Void

    @Query private var payments: [Payment]
    @Query private var subscriptions: [Subscription]
    @Query(sort: \SpendingCategory.sortOrder) private var categories: [SpendingCategory]
    @AppStorage(Preferences.budgetKey) private var budgetText = ""
    /// Any moment of the month shown.
    @State private var shownMonth = Date.now

    private let calendar = Calendar.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                MonthBlock(
                    summary: summary,
                    stillDue: stillDue,
                    budget: budget,
                    calendar: calendar,
                    canGoForward: !showsCurrentMonth,
                    step: step,
                    openSettings: openSettings
                )
                Group {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionLabel(title: "Day by day")
                        DailyChart(days: summary.days)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        SectionLabel(title: "Categories")
                        if categoryLines.isEmpty {
                            Text("Nothing spent this month.")
                                .foregroundStyle(Theme.quiet)
                        }
                        ForEach(categoryLines, id: \.category) { line in
                            CategoryLine(category: line.category, spent: line.spent, budget: line.category?.monthlyBudget)
                        }
                    }
                    if let budget, !finishedMonths(budget: budget).isEmpty {
                        KeptSection(months: finishedMonths(budget: budget))
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
            .padding(.bottom, 32)
        }
        .background(Theme.paper)
        .safeAreaInset(edge: .top, spacing: 0) { statusBarBackground }
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
    }

    /// Carries the block's pink up behind the clock. Over budget the block is black, which would hide
    /// the clock, so the top stays paper.
    private var statusBarBackground: some View {
        let isOver = budget.map { summary.spent + stillDue > $0 } ?? false
        return Color.clear
            .frame(height: 0)
            .background((isOver ? Theme.paper : Theme.pink).ignoresSafeArea(edges: .top))
    }

    private var entries: [SpendingEntry<SpendingCategory>] {
        payments.map { SpendingEntry(date: $0.date, amount: $0.amount, category: $0.category) }
    }

    private var summary: MonthSummary<SpendingCategory> {
        MonthSummary(entries: entries, monthOf: shownMonth, calendar: calendar)
    }

    /// Subscriptions not paid yet this month. Past months have none left.
    private var stillDue: Decimal {
        subscriptions.reduce(0) { $0 + $1.stillDue(in: summary.month, calendar: calendar) }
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

/// The month's main number on a block of pink, which turns black once the month is over budget.
private struct MonthBlock: View {
    let summary: MonthSummary<SpendingCategory>
    let stillDue: Decimal
    let budget: Decimal?
    let calendar: Calendar
    let canGoForward: Bool
    let step: (Int) -> Void
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            monthPicker
            Spacer().frame(height: 12)
            if let left {
                Tag(text: left >= 0 ? "Left" : "Over budget", foreground: block, background: marks)
                MoneyText(abs(left))
                    .headline(72)
            } else {
                Tag(text: "Spent", foreground: block, background: marks)
                MoneyText(summary.spent)
                    .headline(72)
            }
            if let budget, let left {
                BudgetLine(spent: summary.spent + stillDue, budget: budget)
                VStack(alignment: .leading, spacing: 4) {
                    line(summary.spent, "spent of", budget)
                    if let daysLeft = summary.daysLeft(from: .now, calendar: calendar), daysLeft > 0, left > 0 {
                        line(left / Decimal(daysLeft), daysLeft == 1 ? "for today" : "a day for \(daysLeft) more days")
                    }
                    if stillDue > 0 { line(stillDue, "in subscriptions still to come") }
                }
            } else {
                if stillDue > 0 { line(stillDue, "in subscriptions still to come") }
                Button(action: openSettings) {
                    Text("Set a monthly budget").underlinedLink()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(marks)
        .overlay { CropMarks().stroke(marks, lineWidth: Theme.hairline).padding(8) }
        .background(block)
    }

    private var monthPicker: some View {
        HStack(spacing: 0) {
            Text(summary.month.start, format: .dateTime.month(.wide).year())
                .font(Theme.mono(14))
            Spacer()
            arrow("chevron.left", label: "Previous month") { step(-1) }
            arrow("chevron.right", label: "Next month") { step(1) }
                .disabled(!canGoForward)
                .opacity(canGoForward ? 1 : 0.3)
        }
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func line(_ amount: Decimal, _ words: String, _ other: Decimal? = nil) -> some View {
        HStack(spacing: 6) {
            MoneyText(amount)
            Text(words)
            if let other { MoneyText(other) }
        }
        .font(Theme.mono(13))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private var left: Decimal? {
        budget.map { $0 - summary.spent - stillDue }
    }

    private var isOver: Bool { (left ?? 0) < 0 }
    private var block: Color { isOver ? Theme.ink : Theme.pink }
    private var marks: Color { isOver ? Theme.pink : Theme.ink }
}

private struct DailyChart: View {
    let days: [MonthSummary<SpendingCategory>.DayTotal]

    private static let height: CGFloat = 130

    var body: some View {
        Chart(days) { day in
            BarMark(
                x: .value("Day", day.day, unit: .day),
                y: .value("Spent", Double(truncating: day.spent as NSNumber))
            )
            .foregroundStyle(Theme.ink)
            .cornerRadius(0)
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisValueLabel(format: .dateTime.day())
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.quiet)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.mist)
                AxisValueLabel()
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.quiet)
            }
        }
        .frame(height: Self.height)
    }
}

private struct CategoryLine: View {
    let category: SpendingCategory?
    let spent: Decimal
    let budget: Decimal?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CategoryBadge(category: category)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(category.displayName)
                        .font(Theme.grotesk(16))
                    Spacer()
                    MoneyText(spent)
                        .font(Theme.mono(14))
                }
                .frame(minHeight: 34)
                if let budget {
                    BudgetLine(spent: spent, budget: budget)
                    HStack(spacing: 6) {
                        if spent > budget {
                            Tag(text: "Over")
                            MoneyText(spent - budget)
                        } else {
                            MoneyText(budget - spent)
                            Text("left of")
                            MoneyText(budget)
                        }
                    }
                    .font(Theme.mono())
                    .foregroundStyle(Theme.quiet)
                }
            }
        }
    }
}

private struct KeptSection: View {
    let months: [MonthKept]

    private static let monthsShown = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(title: "Kept under budget")
            MoneyText(months.reduce(0) { $0 + $1.kept })
                .headline(46)
            ForEach(months.prefix(Self.monthsShown)) { month in
                HStack {
                    Text(month.month, format: .dateTime.month(.wide).year())
                    Spacer()
                    MoneyText(month.kept)
                        .font(Theme.mono(14))
                }
            }
            Footnote("Each finished month's budget minus what was spent, counted against today's budget.")
        }
    }
}
