import Foundation

/// A payment as the sums see it. `Category` is whatever the caller sorts payments by.
struct SpendingEntry<Category: Hashable> {
    let date: Date
    let amount: Decimal
    let category: Category?
}

/// What was spent in one calendar month: in all, per category and per day.
struct MonthSummary<Category: Hashable> {
    struct CategoryTotal {
        /// Nil is "Uncategorized".
        let category: Category?
        let spent: Decimal
    }

    struct DayTotal: Identifiable {
        let day: Date
        let spent: Decimal
        var id: Date { day }
    }

    let month: DateInterval
    let spent: Decimal
    /// Largest first; only categories with spending.
    let categories: [CategoryTotal]
    /// Every day of the month in order, the days without payments at zero.
    let days: [DayTotal]

    init(entries: [SpendingEntry<Category>], monthOf date: Date, calendar: Calendar) {
        let month = calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 0)
        let inMonth = entries.filter { month.start <= $0.date && $0.date < month.end }

        var byCategory: [Category?: Decimal] = [:]
        var byDay: [Date: Decimal] = [:]
        for entry in inMonth {
            byCategory[entry.category, default: 0] += entry.amount
            byDay[calendar.startOfDay(for: entry.date), default: 0] += entry.amount
        }

        var days: [DayTotal] = []
        var day = month.start
        while day < month.end {
            days.append(DayTotal(day: day, spent: byDay[day] ?? 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        self.month = month
        self.spent = inMonth.reduce(0) { $0 + $1.amount }
        self.categories = byCategory
            .map { CategoryTotal(category: $0.key, spent: $0.value) }
            .sorted { $0.spent > $1.spent }
        self.days = days
    }

    func spent(in category: Category?) -> Decimal {
        categories.first { $0.category == category }?.spent ?? 0
    }

    /// The days still to pay for, today included, when `now` falls in this month; otherwise nil.
    func daysLeft(from now: Date, calendar: Calendar) -> Int? {
        guard month.start <= now, now < month.end else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: month.end).day
    }
}

/// How much of the budget was kept in each finished month.
struct MonthKept: Identifiable {
    let month: Date
    let spent: Decimal
    /// Budget minus spent: negative when the month went over.
    let kept: Decimal
    var id: Date { month }
}

enum BudgetHistory {
    /// Every finished month from the first payment's month to the one before `now`, newest first,
    /// each against today's budget. A month without payments kept the whole budget.
    static func finishedMonths<Category>(
        entries: [SpendingEntry<Category>],
        budget: Decimal,
        now: Date,
        calendar: Calendar
    ) -> [MonthKept] {
        guard let first = entries.map(\.date).min(),
              let currentMonth = calendar.dateInterval(of: .month, for: now)?.start,
              var month = calendar.dateInterval(of: .month, for: first)?.start
        else { return [] }

        var finished: [MonthKept] = []
        while month < currentMonth {
            let spent = MonthSummary(entries: entries, monthOf: month, calendar: calendar).spent
            finished.append(MonthKept(month: month, spent: spent, kept: budget - spent))
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return finished.reversed()
    }
}
