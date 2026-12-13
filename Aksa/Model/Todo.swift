import Foundation
import SwiftData

/// Something to do on a day, once or on chosen weekdays.
@Model
final class TodoItem {
    var text: String
    /// The start of the day it was written for. A repeating one starts on it.
    var day: Date
    /// Calendar weekday numbers (1 is Sunday) it comes back on; empty for a one-time to-do.
    var weekdays: [Int] = []
    /// The day a one-time to-do was ticked.
    var doneDay: Date? = nil
    /// Keeps the list in the order written.
    var created: Date

    @Relationship(deleteRule: .cascade, inverse: \TodoTick.item)
    var ticks: [TodoTick] = []

    init(text: String, day: Date, weekdays: [Int], created: Date) {
        self.text = text
        self.day = day
        self.weekdays = weekdays
        self.created = created
    }

    var facts: TodoFacts {
        TodoFacts(day: day, weekdays: weekdays, doneDay: doneDay, tickedDays: ticks.map(\.day))
    }
}

/// One day a repeating to-do was ticked.
@Model
final class TodoTick {
    var day: Date
    var item: TodoItem?

    init(day: Date) {
        self.day = day
    }
}

/// Adds, ticks and lists to-dos.
struct TodoBook {
    let context: ModelContext
    var calendar = Calendar.current

    /// The to-dos of a day in the order written, each with whether it is ticked there.
    func list(on day: Date, today: Date) throws -> [(item: TodoItem, isDone: Bool)] {
        try context.fetch(FetchDescriptor<TodoItem>(sortBy: [SortDescriptor(\.created)])).compactMap { item in
            TodoList.state(of: item.facts, on: day, today: today, calendar: calendar).map { (item, $0) }
        }
    }

    @discardableResult
    func add(_ text: String, on day: Date, weekdays: [Int], now: Date) throws -> TodoItem {
        let item = TodoItem(text: text, day: calendar.startOfDay(for: day), weekdays: weekdays.sorted(), created: now)
        context.insert(item)
        try context.save()
        return item
    }

    /// Ticks or unticks the to-do as shown on `day`.
    func toggle(_ item: TodoItem, on day: Date) throws {
        let shown = calendar.startOfDay(for: day)
        if item.weekdays.isEmpty {
            item.doneDay = item.doneDay == nil ? shown : nil
        } else if let tick = item.ticks.first(where: { calendar.isDate($0.day, inSameDayAs: shown) }) {
            context.delete(tick)
        } else {
            let tick = TodoTick(day: shown)
            context.insert(tick)
            tick.item = item
        }
        try context.save()
    }
}
