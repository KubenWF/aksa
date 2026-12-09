import Foundation

/// The signed-in user's Google calendars: the ones shown in Google Calendar, read together.
@MainActor
struct GoogleCalendar {
    let account: GoogleAccount
    var calendar = Calendar.current

    /// Every event from the shown calendars that touches the days from `start` up to `end`.
    func events(from start: Date, to end: Date) async throws -> [CalendarEvent] {
        var events: [CalendarEvent] = []
        for entry in try await shownCalendars() {
            var pageToken: String?
            repeat {
                let url = GoogleEvents.eventsURL(calendarID: entry.id, from: start, to: end, pageToken: pageToken)
                let page = try GoogleEvents.eventPage(from: try await account.send(URLRequest(url: url)))
                events += GoogleEvents.events(in: page, calendar: entry, calendar: calendar)
                pageToken = page.nextPageToken
            } while pageToken != nil
        }
        return events
    }

    /// Adds the event to the user's main calendar, and returns the ID Google gave it.
    @discardableResult
    func create(_ draft: EventDraft) async throws -> String {
        let data = try await account.send(GoogleEvents.insertRequest(calendarID: "primary", draft: draft, calendar: calendar))
        struct Created: Decodable { let id: String }
        return try JSONDecoder().decode(Created.self, from: data).id
    }

    func update(_ event: CalendarEvent, to draft: EventDraft) async throws {
        _ = try await account.send(GoogleEvents.patchRequest(calendarID: event.calendarID, eventID: event.id, draft: draft, calendar: calendar))
    }

    func delete(_ event: CalendarEvent) async throws {
        _ = try await account.send(GoogleEvents.deleteRequest(calendarID: event.calendarID, eventID: event.id))
    }

    private func shownCalendars() async throws -> [GoogleCalendarEntry] {
        var entries: [GoogleCalendarEntry] = []
        var pageToken: String?
        repeat {
            let list = try GoogleEvents.calendarList(from: try await account.send(URLRequest(url: GoogleEvents.calendarListURL(pageToken: pageToken))))
            entries += list.items
            pageToken = list.nextPageToken
        } while pageToken != nil
        return entries.filter { $0.selected == true || $0.primary == true }
    }
}
