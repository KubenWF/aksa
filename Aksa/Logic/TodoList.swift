import Foundation

/// What decides on which days a to-do shows, and whether it is ticked there.
struct TodoFacts: Equatable {
    /// The day it was written for. A repeating one starts on it.
    var day: Date
    /// Calendar weekday numbers (1 is Sunday) it comes back on; empty for a one-time to-do.
    var weekdays: [Int] = []
    /// The day a one-time to-do was ticked.
    var doneDay: Date?
    /// The days a repeating to-do was ticked.
    var tickedDays: [Date] = []

    var repeats: Bool { !weekdays.isEmpty }
}

enum TodoList {
    /// Whether the to-do is ticked on `day`, or nil when it is not on that day's list.
    ///
    /// A repeating one shows on its weekdays from its first day on. A one-time one shows on its
    /// day; left unticked past it, it moves to today, and once ticked it stays on the day it was
    /// ticked.
    static func state(of todo: TodoFacts, on day: Date, today: Date, calendar: Calendar) -> Bool? {
        let shown = calendar.startOfDay(for: day)
        let first = calendar.startOfDay(for: todo.day)
        guard todo.repeats else {
            if let done = todo.doneDay {
                return calendar.isDate(done, inSameDayAs: shown) ? true : nil
            }
            return max(first, calendar.startOfDay(for: today)) == shown ? false : nil
        }
        guard shown >= first, todo.weekdays.contains(calendar.component(.weekday, from: shown)) else { return nil }
        return todo.tickedDays.contains { calendar.isDate($0, inSameDayAs: shown) }
    }

    /// "Every day", or the weekdays in the week's own order: "Mon Wed Fri". Empty for a one-time one.
    static func repeatLabel(of weekdays: [Int], calendar: Calendar) -> String {
        let chosen = Set(weekdays)
        if chosen.count == 7 { return "Every day" }
        return weekOrder(calendar).filter(chosen.contains).map { calendar.shortWeekdaySymbols[$0 - 1] }.joined(separator: " ")
    }

    /// The weekday numbers starting from the locale's first day of the week.
    static func weekOrder(_ calendar: Calendar) -> [Int] {
        (0 ..< 7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }
}
