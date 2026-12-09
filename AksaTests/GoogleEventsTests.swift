import Foundation
import Testing
@testable import Aksa

/// Google Calendar's answers, read in Warsaw's time zone.
struct GoogleEventsTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        return calendar
    }

    let entry = GoogleCalendarEntry(id: "me@example.com", summary: "Me", backgroundColor: "#9fe1e7", selected: true, primary: true)

    func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func events(_ json: String) throws -> [CalendarEvent] {
        let page = try GoogleEvents.eventPage(from: Data(json.utf8))
        return GoogleEvents.events(in: page, calendar: entry, calendar: calendar)
    }

    @Test func readsATimedEventInAnotherTimeZone() throws {
        let read = try events(#"""
        {"items":[{"id":"a","summary":" Gym ","location":"Club","start":{"dateTime":"2026-12-09T09:00:00Z"},"end":{"dateTime":"2026-12-09T10:30:00Z"}}]}
        """#)
        let event = try #require(read.first)
        #expect(event.title == "Gym")
        #expect(event.start == date(9, 10))
        #expect(event.end == date(9, 11, 30))
        #expect(!event.isAllDay)
        #expect(event.location == "Club")
        #expect(event.calendarID == "me@example.com")
        #expect(event.colorHex == "#9fe1e7")
    }

    @Test func readsAnAllDayEventOnItsOwnDay() throws {
        let event = try #require(try events(#"""
        {"items":[{"id":"b","summary":"Day off","start":{"date":"2026-12-09"},"end":{"date":"2026-12-10"}}]}
        """#).first)
        #expect(event.isAllDay)
        #expect(event.start == date(9))
        #expect(event.end == date(10))
    }

    @Test func leavesOutCancelledAndUnreadableEvents() throws {
        let read = try events(#"""
        {"items":[
          {"id":"c","status":"cancelled","start":{"dateTime":"2026-12-09T09:00:00Z"},"end":{"dateTime":"2026-12-09T10:00:00Z"}},
          {"id":"d","summary":"No time"},
          {"id":"e","start":{"dateTime":"2026-12-09T09:00:00.000+01:00"},"end":{"dateTime":"2026-12-09T10:00:00.000+01:00"}}
        ]}
        """#)
        #expect(read.map(\.id) == ["e"])
        #expect(read.first?.title == GoogleEvents.untitled)
        #expect(read.first?.start == date(9, 9))
    }

    @Test func readsEachDayOfARepeatingEventAsItsOwn() throws {
        let read = try events(#"""
        {"items":[
          {"id":"r_20261209","summary":"Stand-up","start":{"dateTime":"2026-12-09T09:00:00+01:00"},"end":{"dateTime":"2026-12-09T09:15:00+01:00"}},
          {"id":"r_20261210","summary":"Stand-up","start":{"dateTime":"2026-12-10T09:00:00+01:00"},"end":{"dateTime":"2026-12-10T09:15:00+01:00"}}
        ]}
        """#)
        #expect(GoogleEvents.onDay(read, day: date(10, 12), calendar: calendar).map(\.id) == ["r_20261210"])
    }

    @Test func listsADayAllDayFirstThenByStart() {
        func event(_ id: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
            CalendarEvent(id: id, calendarID: "c", title: id, start: start, end: end, isAllDay: allDay, location: "", colorHex: nil)
        }
        let all = [
            event("late", date(9, 18), date(9, 19)),
            event("early", date(9, 8), date(9, 9)),
            event("allDay", date(9), date(10), allDay: true),
            event("yesterday", date(8, 10), date(8, 11)),
            event("overnight", date(8, 23), date(9, 1)),
            event("endsAtMidnight", date(8, 22), date(9)),
            event("tomorrowAllDay", date(10), date(11), allDay: true),
        ]
        let ids = GoogleEvents.onDay(all, day: date(9, 12), calendar: calendar).map(\.id)
        #expect(ids == ["allDay", "overnight", "early", "late"])
    }

    @Test func asksForOneCalendarsEventsWithItsIDEscaped() throws {
        let url = GoogleEvents.eventsURL(calendarID: "en.polish#holiday@group.v.calendar.google.com", from: date(9), to: date(10), pageToken: "p2")
        #expect(url.absoluteString.hasPrefix(
            "https://www.googleapis.com/calendar/v3/calendars/en.polish%23holiday%40group.v.calendar.google.com/events?"
        ))
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let value = { (name: String) in items.first { $0.name == name }?.value }
        #expect(value("singleEvents") == "true")
        #expect(value("pageToken") == "p2")
        #expect(value("timeMin").flatMap(GoogleEvents.moment) == date(9))
        #expect(value("timeMax").flatMap(GoogleEvents.moment) == date(10))
    }
}
