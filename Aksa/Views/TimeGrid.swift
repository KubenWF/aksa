import SwiftUI

/// Days side by side with the hours down the left: all-day events in a row on top, timed ones as
/// blocks at their hours, the time now as a pink line.
struct TimeGrid: View {
    let days: [Date]
    let events: [CalendarEvent]
    let hourHeight: CGFloat
    /// A single day has room for times and places.
    let detailed: Bool
    let open: (CalendarEvent) -> Void
    let add: (Date) -> Void

    static let gutter: CGFloat = 42
    private static let firstHourShown = 7
    private static let allDayShown = 2

    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            if hasAllDay {
                allDayRow
                Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        hourLines
                        HStack(spacing: 0) {
                            Color.clear.frame(width: Self.gutter, height: 0)
                            ForEach(days, id: \.self) { day in
                                DayColumn(
                                    day: day,
                                    placed: CalendarLayout.timed(events, on: day, calendar: calendar),
                                    hourHeight: hourHeight,
                                    detailed: detailed,
                                    open: open,
                                    add: add
                                )
                            }
                        }
                    }
                    .frame(height: hourHeight * 24)
                    .padding(.vertical, 10)
                }
                .onAppear { proxy.scrollTo(startHour, anchor: .top) }
            }
        }
        .background(Theme.paper)
    }

    private var hourLines: some View {
        VStack(spacing: 0) {
            ForEach(0 ..< 24, id: \.self) { hour in
                HStack(alignment: .top, spacing: 0) {
                    Text(hour == 0 ? "" : String(format: "%02d:00", hour))
                        .font(Theme.mono(9))
                        .foregroundStyle(Theme.quiet)
                        .frame(width: Self.gutter - 6, alignment: .trailing)
                        .padding(.trailing, 6)
                        .offset(y: -6)
                    Rectangle().fill(Theme.mist).frame(height: Theme.hairline)
                }
                .frame(height: hourHeight, alignment: .top)
                .id(hour)
            }
        }
    }

    private var hasAllDay: Bool {
        days.contains { !CalendarLayout.allDay(events, on: $0, calendar: calendar).isEmpty }
    }

    private var allDayRow: some View {
        HStack(alignment: .top, spacing: 0) {
            Text("all day")
                .font(Theme.mono(9))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Theme.quiet)
                .frame(width: Self.gutter - 6, alignment: .trailing)
                .padding(.trailing, 6)
                .padding(.top, 4)
            ForEach(days, id: \.self) { day in
                let allDay = CalendarLayout.allDay(events, on: day, calendar: calendar)
                VStack(spacing: 2) {
                    ForEach(allDay.prefix(Self.allDayShown)) { event in
                        Text(event.title)
                            .font(Theme.grotesk(detailed ? 13 : 10))
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .eventFill(event)
                            .contentShape(Rectangle())
                            .onTapGesture { open(event) }
                    }
                    if allDay.count > Self.allDayShown {
                        Text("+\(allDay.count - Self.allDayShown)")
                            .font(Theme.mono(9))
                    }
                }
                .padding(1)
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
        .padding(.vertical, 4)
    }

    /// Now, when today is shown; seven otherwise.
    private var startHour: Int {
        guard days.contains(where: calendar.isDateInToday) else { return Self.firstHourShown }
        return max(calendar.component(.hour, from: .now) - 1, 0)
    }
}

/// One day's column: empty space to tap, the events in their lanes, and the time now.
private struct DayColumn: View {
    let day: Date
    let placed: [CalendarLayout.Placed]
    let hourHeight: CGFloat
    let detailed: Bool
    let open: (CalendarEvent) -> Void
    let add: (Date) -> Void

    private let calendar = Calendar.current

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { location in
                        add(CalendarLayout.moment(atMinute: Double(location.y / hourHeight * 60), on: day, calendar: calendar))
                    }
                ForEach(placed) { place in
                    let laneWidth = width / CGFloat(place.laneCount)
                    EventBlock(event: place.event, detailed: detailed, minutes: place.endMinute - place.startMinute)
                        .frame(
                            width: max(laneWidth - 2, 0),
                            height: max(CGFloat(place.endMinute - place.startMinute) / 60 * hourHeight - 2, 0)
                        )
                        .offset(x: CGFloat(place.lane) * laneWidth + 1, y: CGFloat(place.startMinute) / 60 * hourHeight + 1)
                        .onTapGesture { open(place.event) }
                }
                if calendar.isDateInToday(day) {
                    TimelineView(.everyMinute) { context in
                        nowLine(at: context.date, width: width)
                    }
                }
            }
        }
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.mist).frame(width: Theme.hairline)
        }
    }

    private func nowLine(at now: Date, width: CGFloat) -> some View {
        let minutes = now.timeIntervalSince(calendar.startOfDay(for: now)) / 60
        return HStack(spacing: 0) {
            Rectangle().fill(Theme.pink).frame(width: 7, height: 7)
            Rectangle().fill(Theme.pink).frame(height: 2)
        }
        .frame(width: width)
        .offset(y: CGFloat(minutes) / 60 * hourHeight - 3.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// An event drawn at its time: its title, and in a day's view its time and place.
private struct EventBlock: View {
    let event: CalendarEvent
    let detailed: Bool
    let minutes: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(event.title)
                .font(Theme.grotesk(detailed ? 14 : 10.5))
                .lineLimit(minutes >= 45 ? 3 : 1)
            if detailed && minutes >= 40 {
                Text("\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                    .font(Theme.mono(10))
            }
            if detailed && minutes >= 75 && !event.location.isEmpty {
                Text(event.location)
                    .font(Theme.text(12))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, detailed ? 6 : 3)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Theme.ink)
        .eventFill(event)
        .clipped()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

extension EventKind {
    var color: Color {
        switch self {
        case .training: Theme.pink
        case .work: Color(hex: 0x8DB9F2)
        case .people: Color(hex: 0xF4DA76)
        case .other: Theme.mist
        }
    }
}

extension View {
    /// An event sorted in Aksa on its kind's colour with a black edge; any other in a wash of its
    /// calendar's colour with that colour as the edge.
    func eventFill(_ event: CalendarEvent) -> some View {
        let edge: Color
        let fill: Color
        if let kind = event.kind {
            edge = Theme.ink
            fill = kind.color
        } else {
            let calendarColor = event.calendarColor
            edge = calendarColor
            fill = calendarColor.opacity(0.28)
        }
        // The wash goes over paper, so the hour lines do not show through.
        return background(fill)
            .background(Theme.paper)
            .overlay(alignment: .leading) { Rectangle().fill(edge).frame(width: 3) }
    }
}

extension CalendarEvent {
    var calendarColor: Color {
        guard let hex = colorHex?.dropFirst(), let value = UInt32(hex, radix: 16) else { return Theme.mist }
        return Color(hex: value)
    }
}
