import Foundation

/// Where events sit in the week and day grids: the week's days, and side-by-side lanes for
/// events at the same time, as Google Calendar draws them.
enum CalendarLayout {
    /// A timed event placed in one day's column, in minutes from that day's midnight.
    struct Placed: Equatable, Identifiable {
        let event: CalendarEvent
        let startMinute: Int
        let endMinute: Int
        let lane: Int
        let laneCount: Int

        var id: String { event.id }
    }

    static let minutesInDay = 24 * 60
    /// The shortest an event is drawn, so a short one can still be read and tapped.
    static let shortestMinutes = 20

    /// The seven days of the week holding `day`, starting on the locale's first weekday.
    static func week(containing day: Date, calendar: Calendar) -> [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: day)?.start else { return [day] }
        return (0 ..< 7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// The span of days to load for the screen.
    static func interval(of days: [Date], calendar: Calendar) -> DateInterval? {
        guard let first = days.first, let last = days.last,
              let end = calendar.dateInterval(of: .day, for: last)?.end
        else { return nil }
        return DateInterval(start: calendar.startOfDay(for: first), end: end)
    }

    static func allDay(_ events: [CalendarEvent], on day: Date, calendar: Calendar) -> [CalendarEvent] {
        GoogleEvents.onDay(events, day: day, calendar: calendar).filter(\.isAllDay)
    }

    /// The day's timed events, cut to the day, each in a lane beside the ones it overlaps.
    static func timed(_ events: [CalendarEvent], on day: Date, calendar: Calendar) -> [Placed] {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return [] }
        let spans = GoogleEvents.onDay(events, day: day, calendar: calendar)
            .filter { !$0.isAllDay }
            .map { event -> (CalendarEvent, Int, Int) in
                let start = minutes(max(event.start, interval.start), from: interval.start)
                let end = minutes(min(event.end, interval.end), from: interval.start)
                return (event, start, max(end, min(start + shortestMinutes, minutesInDay)))
            }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.2 > $1.2 }

        var placed: [Placed] = []
        var group: [(CalendarEvent, Int, Int, Int)] = []
        var laneEnds: [Int] = []
        var groupEnd = 0

        func closeGroup() {
            placed += group.map { Placed(event: $0.0, startMinute: $0.1, endMinute: $0.2, lane: $0.3, laneCount: laneEnds.count) }
            group = []
            laneEnds = []
        }

        for (event, start, end) in spans {
            if !group.isEmpty && start >= groupEnd { closeGroup() }
            let lane = laneEnds.firstIndex { $0 <= start } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(end) } else { laneEnds[lane] = end }
            group.append((event, start, end, lane))
            groupEnd = group.count == 1 ? end : max(groupEnd, end)
        }
        closeGroup()
        return placed
    }

    /// The moment a tap in a day's column means, to the half hour.
    static func moment(atMinute minute: Double, on day: Date, calendar: Calendar) -> Date {
        let rounded = Int(minute / 30) * 30
        let clamped = min(max(rounded, 0), minutesInDay - 30)
        return calendar.date(byAdding: .minute, value: clamped, to: calendar.startOfDay(for: day)) ?? day
    }

    private static func minutes(_ date: Date, from start: Date) -> Int {
        Int(date.timeIntervalSince(start) / 60)
    }
}
