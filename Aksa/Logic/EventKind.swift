import Foundation

/// What an event is for. Aksa keeps it in the Google event, where only Aksa reads it, and colours
/// the event to match, so it also stands out in Google Calendar.
enum EventKind: String, CaseIterable, Sendable {
    case training, work, people, other

    /// The key of the private property the kind is stored under in Google.
    static let propertyKey = "aksaKind"
    /// The key of the training a Training event is planned as.
    static let trainingKey = "aksaTraining"

    var name: String {
        switch self {
        case .training: "Training"
        case .work: "Work"
        case .people: "People"
        case .other: "Other"
        }
    }

    /// Google Calendar's own event colours: Flamingo, Blueberry and Banana. Other keeps the
    /// calendar's colour.
    var googleColorID: String? {
        switch self {
        case .training: "4"
        case .work: "9"
        case .people: "5"
        case .other: nil
        }
    }
}

/// An event as typed in Aksa, before it goes to Google.
struct EventDraft: Equatable, Sendable {
    var title: String
    var kind: EventKind
    var isAllDay: Bool
    /// For an all-day event, the first day at midnight.
    var start: Date
    /// For an all-day event, the last day at midnight: the day is included. Google's end is the
    /// day after.
    var end: Date
    var location: String
    /// The training planned, by name; only for a Training event.
    var trainingName: String? = nil

    static let length: TimeInterval = 60 * 60
    private static let firstHourOfAnotherDay = 9

    /// A new hour-long event: on today, from the next full hour; on another day, from nine.
    static func new(on day: Date, now: Date, calendar: Calendar) -> EventDraft {
        let start: Date
        if calendar.isDate(day, inSameDayAs: now) {
            let hourStart = calendar.dateInterval(of: .hour, for: now)?.start ?? now
            start = calendar.date(byAdding: .hour, value: 1, to: hourStart) ?? now
        } else {
            start = calendar.date(bySettingHour: firstHourOfAnotherDay, minute: 0, second: 0, of: day) ?? day
        }
        return EventDraft(at: start)
    }

    init(at start: Date) {
        self.init(title: "", kind: .other, isAllDay: false, start: start, end: start.addingTimeInterval(Self.length), location: "")
    }

    init(title: String, kind: EventKind, isAllDay: Bool, start: Date, end: Date, location: String) {
        self.title = title
        self.kind = kind
        self.isAllDay = isAllDay
        self.start = start
        self.end = end
        self.location = location
    }

    init(event: CalendarEvent, calendar: Calendar) {
        let lastDay = calendar.date(byAdding: .day, value: -1, to: event.end) ?? event.start
        self.init(
            title: event.title == GoogleEvents.untitled ? "" : event.title,
            kind: event.kind ?? .other,
            isAllDay: event.isAllDay,
            start: event.start,
            end: event.isAllDay ? max(lastDay, event.start) : event.end,
            location: event.location
        )
        trainingName = event.trainingName
    }

    /// The training sent to Google: none unless this is a Training event.
    var plannedTraining: String? {
        kind == .training ? trainingName : nil
    }

    /// The end at a picked time of day: on the start's day, or the next day when that time does
    /// not come after the start, as for an evening running past midnight.
    static func end(atTimeOf picked: Date, after start: Date, calendar: Calendar) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: picked)
        guard let sameDay = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: start)
        else { return picked }
        return sameDay > start ? sameDay : calendar.date(byAdding: .day, value: 1, to: sameDay) ?? sameDay
    }

    var isValid: Bool {
        isAllDay ? end >= start : end > start
    }
}
