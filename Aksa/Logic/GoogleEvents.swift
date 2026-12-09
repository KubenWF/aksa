import Foundation

/// One event from Google Calendar, as Aksa shows it. A repeating event comes as one of these per
/// day it happens, each with its own ID.
struct CalendarEvent: Identifiable, Equatable, Sendable {
    let id: String
    let calendarID: String
    let title: String
    let start: Date
    /// Exclusive: an all-day event on the 9th ends at midnight starting the 10th.
    let end: Date
    let isAllDay: Bool
    let location: String
    /// The calendar's colour from Google, such as "#9fe1e7".
    let colorHex: String?
    /// Nil for an event not made or sorted in Aksa.
    var kind: EventKind? = nil
    /// False on calendars the user only reads, such as holidays.
    var canEdit = true
    /// The training a Training event is planned as.
    var trainingName: String? = nil
}

/// A calendar from the list the user sees in Google Calendar.
struct GoogleCalendarEntry: Decodable, Equatable, Sendable {
    let id: String
    let summary: String?
    let backgroundColor: String?
    /// Whether it is shown in Google Calendar. Missing means not shown.
    let selected: Bool?
    let primary: Bool?
    /// "owner", "writer", "reader" or "freeBusyReader".
    var accessRole: String? = nil

    var canEdit: Bool { accessRole == "owner" || accessRole == "writer" }
}

/// Reads Google Calendar's answers. All-day dates are read in the given calendar's time zone,
/// so a day off stays on its day.
enum GoogleEvents {
    struct CalendarList: Decodable {
        let items: [GoogleCalendarEntry]
        let nextPageToken: String?
    }

    struct EventPage: Decodable {
        let items: [Event]
        let nextPageToken: String?
    }

    struct Event: Decodable {
        let id: String
        let status: String?
        let summary: String?
        let location: String?
        let start: Time?
        let end: Time?
        let extendedProperties: Properties?
    }

    struct Properties: Decodable {
        let `private`: [String: String]?
    }

    struct Time: Decodable {
        let date: String?
        let dateTime: String?
    }

    static let untitled = "(No title)"

    static func calendarList(from data: Data) throws -> CalendarList {
        try JSONDecoder().decode(CalendarList.self, from: data)
    }

    static func eventPage(from data: Data) throws -> EventPage {
        try JSONDecoder().decode(EventPage.self, from: data)
    }

    /// The page's events, leaving out cancelled ones and any without a readable time.
    static func events(
        in page: EventPage, calendar entry: GoogleCalendarEntry, calendar: Calendar
    ) -> [CalendarEvent] {
        page.items.compactMap { event in
            guard event.status != "cancelled",
                  let start = event.start, let end = event.end,
                  let startDate = date(start, calendar: calendar),
                  let endDate = date(end, calendar: calendar)
            else { return nil }
            let title = event.summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return CalendarEvent(
                id: event.id,
                calendarID: entry.id,
                title: title.isEmpty ? untitled : title,
                start: startDate,
                end: max(endDate, startDate),
                isAllDay: start.date != nil,
                location: event.location ?? "",
                colorHex: entry.backgroundColor,
                kind: event.extendedProperties?.private?[EventKind.propertyKey].flatMap(EventKind.init(rawValue:)),
                canEdit: entry.canEdit,
                trainingName: event.extendedProperties?.private?[EventKind.trainingKey].flatMap { $0.isEmpty ? nil : $0 }
            )
        }
    }

    /// The events that touch the day, all-day ones first, then by start.
    static func onDay(_ events: [CalendarEvent], day: Date, calendar: Calendar) -> [CalendarEvent] {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return [] }
        return events
            .filter { touches($0, interval) }
            .sorted { first, second in
                if first.isAllDay != second.isAllDay { return first.isAllDay }
                if first.start != second.start { return first.start < second.start }
                return first.title < second.title
            }
    }

    /// The query for one calendar's events between two moments, repeating events opened out.
    static func eventsURL(calendarID: String, from start: Date, to end: Date, pageToken: String?) -> URL {
        var components = URLComponents(url: apiURL(eventsPath(calendarID)), resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "timeMin", value: rfc3339(start)),
            URLQueryItem(name: "timeMax", value: rfc3339(end)),
            URLQueryItem(name: "singleEvents", value: "true"),
            URLQueryItem(name: "orderBy", value: "startTime"),
            URLQueryItem(name: "maxResults", value: "250"),
        ]
        if let pageToken { items.append(URLQueryItem(name: "pageToken", value: pageToken)) }
        components.queryItems = items
        return components.url!
    }

    // MARK: Changing events

    /// A new event in the calendar. "primary" is the user's main one.
    static func insertRequest(calendarID: String, draft: EventDraft, calendar: Calendar) throws -> URLRequest {
        try jsonRequest("POST", eventsPath(calendarID), body: EventBody(draft: draft, calendar: calendar))
    }

    /// Changes only what Aksa edits, so guests, reminders and descriptions set elsewhere stay.
    static func patchRequest(calendarID: String, eventID: String, draft: EventDraft, calendar: Calendar) throws -> URLRequest {
        try jsonRequest("PATCH", eventsPath(calendarID) + "/" + pathComponent(eventID), body: EventBody(draft: draft, calendar: calendar))
    }

    static func deleteRequest(calendarID: String, eventID: String) -> URLRequest {
        var request = URLRequest(url: apiURL(eventsPath(calendarID) + "/" + pathComponent(eventID)))
        request.httpMethod = "DELETE"
        return request
    }

    /// What Google is sent for an event. Both kinds of time are always sent, one of them empty,
    /// so a change between all-day and timed replaces the other.
    struct EventBody: Encodable {
        let summary: String
        let location: String
        let start: TimeBody
        let end: TimeBody
        let colorId: String?
        let extendedProperties: [String: [String: String]]

        init(draft: EventDraft, calendar: Calendar) {
            summary = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            location = draft.location.trimmingCharacters(in: .whitespacesAndNewlines)
            if draft.isAllDay {
                let dayAfter = calendar.date(byAdding: .day, value: 1, to: draft.end) ?? draft.end
                start = TimeBody(date: GoogleEvents.day(draft.start, calendar: calendar))
                end = TimeBody(date: GoogleEvents.day(dayAfter, calendar: calendar))
            } else {
                start = TimeBody(dateTime: GoogleEvents.rfc3339(draft.start), timeZone: calendar.timeZone.identifier)
                end = TimeBody(dateTime: GoogleEvents.rfc3339(draft.end), timeZone: calendar.timeZone.identifier)
            }
            colorId = draft.kind.googleColorID
            // An empty training takes back one set before, since a change only adds properties.
            extendedProperties = ["private": [
                EventKind.propertyKey: draft.kind.rawValue,
                EventKind.trainingKey: draft.plannedTraining ?? "",
            ]]
        }

        enum CodingKeys: String, CodingKey {
            case summary, location, start, end, colorId, extendedProperties
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(summary, forKey: .summary)
            try container.encode(location, forKey: .location)
            try container.encode(start, forKey: .start)
            try container.encode(end, forKey: .end)
            // Null puts back the calendar's colour after an earlier kind set one.
            try container.encode(colorId, forKey: .colorId)
            try container.encode(extendedProperties, forKey: .extendedProperties)
        }
    }

    struct TimeBody: Encodable {
        var date: String?
        var dateTime: String?
        var timeZone: String?

        enum CodingKeys: String, CodingKey { case date, dateTime, timeZone }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(date, forKey: .date)
            try container.encode(dateTime, forKey: .dateTime)
            try container.encode(timeZone, forKey: .timeZone)
        }
    }

    /// "2026-12-09", in the calendar's time zone.
    static func day(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func eventsPath(_ calendarID: String) -> String {
        "/calendar/v3/calendars/\(pathComponent(calendarID))/events"
    }

    private static func apiURL(_ percentEncodedPath: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.googleapis.com"
        components.percentEncodedPath = percentEncodedPath
        return components.url!
    }

    private static func jsonRequest(_ method: String, _ path: String, body: some Encodable) throws -> URLRequest {
        var request = URLRequest(url: apiURL(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    static func calendarListURL(pageToken: String?) -> URL {
        var components = URLComponents(string: "https://www.googleapis.com/calendar/v3/users/me/calendarList")!
        if let pageToken { components.queryItems = [URLQueryItem(name: "pageToken", value: pageToken)] }
        return components.url!
    }

    // MARK: Reading times

    private static func touches(_ event: CalendarEvent, _ interval: DateInterval) -> Bool {
        if event.start == event.end { return interval.start <= event.start && event.start < interval.end }
        return event.start < interval.end && event.end > interval.start
    }

    private static func date(_ time: Time, calendar: Calendar) -> Date? {
        if let dateTime = time.dateTime { return moment(dateTime) }
        guard let date = time.date else { return nil }
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// "2026-12-09T10:00:00+01:00", with or without fractions of a second.
    static func moment(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: .iso8601) { return date }
        let withFractions = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try? withFractions.parse(text)
    }

    static func rfc3339(_ date: Date) -> String {
        date.formatted(.iso8601)
    }

    /// Calendar IDs hold "@" and "#", which must not end the path.
    private static let pathAllowed = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func pathComponent(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: pathAllowed) ?? text
    }
}
