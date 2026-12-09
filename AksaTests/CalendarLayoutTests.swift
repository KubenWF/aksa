import Foundation
import Testing
@testable import Aksa

/// The week and day grids, and the events Aksa sends to Google, in Warsaw's time zone.
struct CalendarLayoutTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        calendar.firstWeekday = 2
        return calendar
    }

    func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func event(_ id: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: id, calendarID: "primary", title: id, start: start, end: end, isAllDay: allDay, location: "", colorHex: nil)
    }

    func body(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: Grid

    @Test func showsTheWeekFromMonday() {
        let week = CalendarLayout.week(containing: date(9, 15), calendar: calendar)
        #expect(week.first == date(7))
        #expect(week.last == date(13))
        #expect(CalendarLayout.interval(of: week, calendar: calendar) == DateInterval(start: date(7), end: date(14)))
    }

    @Test func putsOverlappingEventsSideBySide() {
        let placed = CalendarLayout.timed([
            event("a", date(9, 10), date(9, 12)),
            event("b", date(9, 11), date(9, 13)),
            event("c", date(9, 12), date(9, 13)),
            event("d", date(9, 15), date(9, 16)),
        ], on: date(9), calendar: calendar)
        let lanes = Dictionary(uniqueKeysWithValues: placed.map { ($0.event.id, ($0.lane, $0.laneCount)) })
        #expect(lanes["a"]! == (0, 2))
        #expect(lanes["b"]! == (1, 2))
        #expect(lanes["c"]! == (0, 2))
        #expect(lanes["d"]! == (0, 1))
    }

    @Test func cutsAnOvernightEventToEachDay() {
        let overnight = event("night", date(9, 22), date(10, 2))
        let first = CalendarLayout.timed([overnight], on: date(9), calendar: calendar).first
        let second = CalendarLayout.timed([overnight], on: date(10), calendar: calendar).first
        #expect(first?.startMinute == 22 * 60)
        #expect(first?.endMinute == 24 * 60)
        #expect(second?.startMinute == 0)
        #expect(second?.endMinute == 2 * 60)
    }

    @Test func drawsAShortEventTallEnoughToTap() {
        let placed = CalendarLayout.timed([event("blink", date(9, 10), date(9, 10, 5))], on: date(9), calendar: calendar)
        #expect(placed.first?.endMinute == 10 * 60 + CalendarLayout.shortestMinutes)
    }

    @Test func keepsAllDayEventsOutOfTheHours() {
        let events = [event("off", date(9), date(10), allDay: true), event("gym", date(9, 18), date(9, 19))]
        #expect(CalendarLayout.allDay(events, on: date(9), calendar: calendar).map(\.id) == ["off"])
        #expect(CalendarLayout.timed(events, on: date(9), calendar: calendar).map(\.event.id) == ["gym"])
    }

    @Test func readsATapToTheHalfHour() {
        #expect(CalendarLayout.moment(atMinute: 14 * 60 + 47, on: date(9), calendar: calendar) == date(9, 14, 30))
        #expect(CalendarLayout.moment(atMinute: 24 * 60 + 5, on: date(9), calendar: calendar) == date(9, 23, 30))
        #expect(CalendarLayout.moment(atMinute: -3, on: date(9), calendar: calendar) == date(9))
    }

    // MARK: Drafts

    @Test func startsANewEventTodayAtTheNextHour() {
        let draft = EventDraft.new(on: date(9), now: date(9, 14, 20), calendar: calendar)
        #expect(draft.start == date(9, 15))
        #expect(draft.end == date(9, 16))
    }

    @Test func startsANewEventOnAnotherDayAtNine() {
        let draft = EventDraft.new(on: date(11, 20), now: date(9, 14, 20), calendar: calendar)
        #expect(draft.start == date(11, 9))
    }

    @Test func editsAnAllDayEventByItsLastDay() {
        let draft = EventDraft(event: event("trip", date(9), date(12), allDay: true), calendar: calendar)
        #expect(draft.start == date(9))
        #expect(draft.end == date(11))
    }

    @Test func endsAtThePickedTimeOfTheStartsDay() {
        #expect(EventDraft.end(atTimeOf: date(20, 15, 30), after: date(9, 14), calendar: calendar) == date(9, 15, 30))
    }

    @Test func endsTheNextDayWhenThatTimeComesFirst() {
        #expect(EventDraft.end(atTimeOf: date(9, 1), after: date(9, 22), calendar: calendar) == date(10, 1))
        #expect(EventDraft.end(atTimeOf: date(9, 22), after: date(9, 22), calendar: calendar) == date(10, 22))
    }

    @Test func refusesAnEventThatEndsBeforeItStarts() {
        var draft = EventDraft(at: date(9, 10))
        draft.end = date(9, 9)
        #expect(!draft.isValid)
    }

    // MARK: Requests

    @Test func sendsATimedEventWithItsKindAndTimeZone() throws {
        let draft = EventDraft(title: " Gym ", kind: .training, isAllDay: false, start: date(9, 18), end: date(9, 19), location: "Club")
        let request = try GoogleEvents.insertRequest(calendarID: "primary", draft: draft, calendar: calendar)
        let sent = try body(request)
        let start = try #require(sent["start"] as? [String: Any])
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/calendar/v3/calendars/primary/events")
        #expect(sent["summary"] as? String == "Gym")
        #expect(sent["colorId"] as? String == "4")
        #expect((sent["extendedProperties"] as? [String: [String: String]])?["private"]?["aksaKind"] == "training")
        #expect((start["dateTime"] as? String).flatMap(GoogleEvents.moment) == date(9, 18))
        #expect(start["timeZone"] as? String == "Europe/Warsaw")
        #expect(start["date"] is NSNull)
    }

    @Test func sendsAnAllDayEventEndingTheDayAfter() throws {
        let draft = EventDraft(title: "Trip", kind: .people, isAllDay: true, start: date(9), end: date(11), location: "")
        let sent = try body(try GoogleEvents.insertRequest(calendarID: "primary", draft: draft, calendar: calendar))
        #expect((sent["start"] as? [String: Any])?["date"] as? String == "2026-12-09")
        #expect((sent["end"] as? [String: Any])?["date"] as? String == "2026-12-12")
        #expect((sent["end"] as? [String: Any])?["dateTime"] is NSNull)
    }

    @Test func clearsTheColourForOther() throws {
        let draft = EventDraft(title: "Call", kind: .other, isAllDay: false, start: date(9, 10), end: date(9, 11), location: "")
        let request = try GoogleEvents.patchRequest(calendarID: "me@example.com", eventID: "abc_20261209", draft: draft, calendar: calendar)
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.absoluteString == "https://www.googleapis.com/calendar/v3/calendars/me%40example.com/events/abc_20261209")
        #expect(try body(request)["colorId"] is NSNull)
    }

    @Test func deletesByCalendarAndEvent() {
        let request = GoogleEvents.deleteRequest(calendarID: "primary", eventID: "abc")
        #expect(request.httpMethod == "DELETE")
        #expect(request.url?.path() == "/calendar/v3/calendars/primary/events/abc")
    }

    @Test func sendsTheTrainingPlannedOnlyForATraining() throws {
        var draft = EventDraft(title: "Legs", kind: .training, isAllDay: false, start: date(9, 18), end: date(9, 19), location: "")
        draft.trainingName = "2nd Training"
        let planned = try body(try GoogleEvents.insertRequest(calendarID: "primary", draft: draft, calendar: calendar))
        #expect((planned["extendedProperties"] as? [String: [String: String]])?["private"]?["aksaTraining"] == "2nd Training")

        draft.kind = .work
        let changed = try body(try GoogleEvents.insertRequest(calendarID: "primary", draft: draft, calendar: calendar))
        #expect((changed["extendedProperties"] as? [String: [String: String]])?["private"]?["aksaTraining"] == "")
    }

    @Test func readsTheTrainingPlanned() throws {
        let page = try GoogleEvents.eventPage(from: Data(#"""
        {"items":[
          {"id":"a","start":{"dateTime":"2026-12-09T18:00:00+01:00"},"end":{"dateTime":"2026-12-09T19:00:00+01:00"},"extendedProperties":{"private":{"aksaKind":"training","aksaTraining":"1st Training"}}},
          {"id":"b","start":{"dateTime":"2026-12-09T18:00:00+01:00"},"end":{"dateTime":"2026-12-09T19:00:00+01:00"},"extendedProperties":{"private":{"aksaKind":"work","aksaTraining":""}}}
        ]}
        """#.utf8))
        let entry = GoogleCalendarEntry(id: "p", summary: nil, backgroundColor: nil, selected: true, primary: true, accessRole: "owner")
        let events = GoogleEvents.events(in: page, calendar: entry, calendar: calendar)
        #expect(events.map(\.trainingName) == ["1st Training", nil])
        #expect(EventDraft(event: events[0], calendar: calendar).trainingName == "1st Training")
    }

    @Test func readsTheKindAndWhetherTheCalendarCanBeChanged() throws {
        let page = try GoogleEvents.eventPage(from: Data(#"""
        {"items":[
          {"id":"a","summary":"Gym","start":{"dateTime":"2026-12-09T18:00:00+01:00"},"end":{"dateTime":"2026-12-09T19:00:00+01:00"},"extendedProperties":{"private":{"aksaKind":"training"}}},
          {"id":"b","summary":"Lunch","start":{"dateTime":"2026-12-09T12:00:00+01:00"},"end":{"dateTime":"2026-12-09T13:00:00+01:00"}}
        ]}
        """#.utf8))
        let holidays = GoogleCalendarEntry(id: "h", summary: "Holidays", backgroundColor: nil, selected: true, primary: nil, accessRole: "reader")
        let events = GoogleEvents.events(in: page, calendar: holidays, calendar: calendar)
        #expect(events.map(\.kind) == [.training, nil])
        #expect(events.allSatisfy { !$0.canEdit })
    }
}
