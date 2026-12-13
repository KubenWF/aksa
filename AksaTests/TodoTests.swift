import Foundation
import SwiftData
import Testing
@testable import Aksa

/// Which to-dos a day shows, and ticking them.
@MainActor
struct TodoTests {
    let calendar: Calendar = {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        utc.firstWeekday = 2
        return utc
    }()
    /// A Wednesday, 2026-12-09, at noon.
    let wednesday = Date(timeIntervalSince1970: 1_796_817_600)

    func day(_ offset: Int) -> Date { wednesday.addingTimeInterval(Double(offset) * 86_400) }

    func state(_ todo: TodoFacts, on offset: Int, today: Int = 0) -> Bool? {
        TodoList.state(of: todo, on: day(offset), today: day(today), calendar: calendar)
    }

    @Test func theDayIsAWednesday() {
        #expect(calendar.component(.weekday, from: wednesday) == 4)
    }

    @Test func aOneTimeToDoShowsOnItsDayOnly() {
        let todo = TodoFacts(day: day(2))
        #expect(state(todo, on: 2) == false)
        #expect(state(todo, on: 1) == nil)
        #expect(state(todo, on: 3) == nil)
    }

    @Test func anUnfinishedOneMovesToToday() {
        let todo = TodoFacts(day: day(-3))
        #expect(state(todo, on: 0) == false)
        #expect(state(todo, on: -3) == nil)
        #expect(state(todo, on: 1) == nil)
    }

    @Test func aTickedOneStaysOnTheDayItWasTicked() {
        let todo = TodoFacts(day: day(-3), doneDay: day(0))
        #expect(state(todo, on: 0, today: 2) == true)
        #expect(state(todo, on: 2, today: 2) == nil)
    }

    @Test func aRepeatingOneShowsOnItsWeekdaysFromItsFirstDay() {
        // Wednesday and Friday.
        let todo = TodoFacts(day: day(0), weekdays: [4, 6], tickedDays: [day(2)])
        #expect(state(todo, on: 0) == false)
        #expect(state(todo, on: 1) == nil)
        #expect(state(todo, on: 2) == true)
        #expect(state(todo, on: 7) == false)
        #expect(state(todo, on: -7) == nil)
    }

    @Test func namesTheWeekdaysInTheWeeksOrder() {
        #expect(TodoList.repeatLabel(of: [1, 4, 2], calendar: calendar) == "Mon Wed Sun")
        #expect(TodoList.repeatLabel(of: Array(1 ... 7), calendar: calendar) == "Every day")
        #expect(TodoList.repeatLabel(of: [], calendar: calendar) == "")
    }

    @Test func ticksEachDayOfARepeatingOneApart() throws {
        let container = try ModelContainer(for: TodoItem.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let book = TodoBook(context: container.mainContext, calendar: calendar)
        let daily = try book.add("Vitamins", on: day(0), weekdays: Array(1 ... 7), now: day(0))
        let once = try book.add("Call the bank", on: day(0), weekdays: [], now: day(0).addingTimeInterval(1))

        try book.toggle(daily, on: day(1))
        try book.toggle(once, on: day(0))
        #expect(try book.list(on: day(0), today: day(0)).map(\.isDone) == [false, true])
        #expect(try book.list(on: day(1), today: day(0)).map(\.item.text) == ["Vitamins"])
        #expect(try book.list(on: day(1), today: day(0)).map(\.isDone) == [true])

        try book.toggle(daily, on: day(1))
        try book.toggle(once, on: day(0))
        #expect(daily.ticks.isEmpty)
        #expect(try book.list(on: day(3), today: day(3)).map(\.item.text) == ["Vitamins", "Call the bank"])
    }
}
