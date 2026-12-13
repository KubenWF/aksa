import SwiftData
import SwiftUI

/// The Google calendars as a week or a single day, hours down the side, as Google Calendar shows
/// them. Tapping a date opens its day; tapping an empty hour adds an event there.
struct CalendarView: View {
    enum Mode: String, CaseIterable {
        case week = "Week"
        case day = "Day"
    }

    /// Any moment of the day chosen.
    @Binding var day: Date
    /// Set by the + in the menu bar.
    @Binding var adding: Bool

    @Environment(GoogleAccount.self) private var google
    @State private var mode = Mode.week
    @State private var events: [CalendarEvent] = []
    @State private var loading = false
    @State private var failure: String?
    @State private var editing: Editing?
    @State private var openedTraining: CalendarEvent?
    @State private var foodEditing: FoodSheet?
    @State private var todoEditing: TodoSheet?
    /// Raised after a change, so the week loads again.
    @State private var revision = 0

    private let calendar = Calendar.current

    /// A food to change, or nil to add one on the day shown.
    private struct FoodSheet: Identifiable {
        let id = UUID()
        let food: FoodEntry?
    }

    private struct Editing: Identifiable {
        let id = UUID()
        let draft: EventDraft
        let event: CalendarEvent?
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if google.isSignedIn {
                WeekStrip(days: week, selected: day) { picked in
                    day = picked
                    mode = .day
                }
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: Theme.hairline) }
                if mode == .day {
                    DayFoodRow(day: day) { food in
                        foodEditing = FoodSheet(food: food)
                    } add: {
                        foodEditing = FoodSheet(food: nil)
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.mist).frame(height: Theme.hairline) }
                    DayTodoRow(day: day) { todoEditing = TodoSheet(item: $0) }
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.mist).frame(height: Theme.hairline) }
                }
                if let failure {
                    Footnote(failure)
                        .padding(.horizontal, Theme.margin)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.mist)
                }
                TimeGrid(
                    days: mode == .week ? week : [day],
                    events: events,
                    hourHeight: mode == .week ? 44 : 60,
                    detailed: mode == .day,
                    open: { event in
                        if event.kind == .training && event.trainingName != nil {
                            openedTraining = event
                        } else {
                            editing = Editing(draft: EventDraft(event: event, calendar: calendar), event: event)
                        }
                    },
                    add: { moment in
                        editing = Editing(draft: EventDraft(at: moment), event: nil)
                    }
                )
                .id(mode)
                .refreshable { await load() }
            } else {
                signedOut
            }
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .task(id: LoadKey(weekStart: week.first ?? day, signedIn: google.isSignedIn, revision: revision)) {
            await load()
        }
        .onChange(of: adding) { _, requested in
            guard requested else { return }
            adding = false
            if google.isSignedIn {
                editing = Editing(draft: .new(on: day, now: .now, calendar: calendar), event: nil)
            }
        }
        .sheet(item: $editing) { editing in
            EventEditor(draft: editing.draft, event: editing.event) { revision += 1 }
        }
        .sheet(item: $foodEditing) { sheet in
            FoodEditor(food: sheet.food, day: day)
        }
        .sheet(item: $todoEditing) { sheet in
            TodoEditor(item: sheet.item, day: day)
        }
        .sheet(item: $openedTraining) { event in
            TrainingEventView(event: event) { revision += 1 }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .headline(40)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if loading {
                    ProgressView().controlSize(.small)
                }
                StepArrows(unit: mode == .week ? "week" : "day", canGoForward: true) { step in
                    let unit: Calendar.Component = mode == .week ? .weekOfYear : .day
                    day = calendar.date(byAdding: unit, value: step, to: day) ?? day
                }
            }
            HStack {
                BlockPicker(selection: $mode, choices: Mode.allCases, height: 30)
                    .frame(width: 132)
                    .border(Theme.ink, width: Theme.hairline)
                Spacer()
                if !showsToday {
                    Button { day = .now } label: { Text("Today").underlinedLink() }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var signedOut: some View {
        VStack(alignment: .leading, spacing: 20) {
            Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
            Text("See your Google Calendar here.")
                .headline(32)
                .lineLimit(2)
            GoogleSignInButton()
            Spacer()
        }
        .padding(.horizontal, Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var week: [Date] {
        CalendarLayout.week(containing: day, calendar: calendar)
    }

    private var showsToday: Bool {
        mode == .week ? week.contains { calendar.isDateInToday($0) } : calendar.isDateInToday(day)
    }

    /// "December", "Dec – Jan" for a week across two months, with the year when it is not this one.
    private var title: String {
        let shown = mode == .week ? week : [day]
        guard let first = shown.first, let last = shown.last else { return "" }
        let sameYear = calendar.isDate(first, equalTo: .now, toGranularity: .year)
        if calendar.isDate(first, equalTo: last, toGranularity: .month) {
            return first.formatted(sameYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
        }
        let from = first.formatted(.dateTime.month(.abbreviated))
        let to = last.formatted(sameYear ? .dateTime.month(.abbreviated) : .dateTime.month(.abbreviated).year())
        return "\(from) – \(to)"
    }

    private func load() async {
        guard google.isSignedIn, let interval = CalendarLayout.interval(of: week, calendar: calendar) else {
            events = []
            return
        }
        loading = true
        defer { loading = false }
        do {
            events = try await GoogleCalendar(account: google).events(from: interval.start, to: interval.end)
            failure = nil
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            failure = error.localizedDescription
        }
    }

    private struct LoadKey: Equatable {
        let weekStart: Date
        let signedIn: Bool
        let revision: Int
    }
}

/// The week's dates over the grid's columns: today on pink, the chosen day on black, and a dot
/// under the days with food logged.
private struct WeekStrip: View {
    let days: [Date]
    let selected: Date
    let pick: (Date) -> Void

    @Query private var foods: [FoodEntry]
    private let calendar = Calendar.current
    private static let mark: CGFloat = 30
    private static let dot: CGFloat = 5

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: TimeGrid.gutter, height: 0)
            ForEach(days, id: \.self) { day in
                Button { pick(day) } label: {
                    VStack(spacing: 4) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(Theme.mono(10))
                            .foregroundStyle(Theme.quiet)
                        Text(day.formatted(.dateTime.day()))
                            .font(Theme.grotesk(16))
                            .monospacedDigit()
                            .foregroundStyle(number(day))
                            .frame(width: Self.mark, height: Self.mark)
                            .background(background(day))
                        Rectangle()
                            .fill(ateOn(day) ? foodTint : .clear)
                            .frame(width: Self.dot, height: Self.dot)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (ateOn(day) ? ", food logged" : ""))
                .accessibilityAddTraits(isSelected(day) ? .isSelected : [])
            }
        }
    }

    private func ateOn(_ day: Date) -> Bool {
        foods.contains { calendar.isDate($0.date, inSameDayAs: day) }
    }

    private func isSelected(_ day: Date) -> Bool { calendar.isDate(day, inSameDayAs: selected) }

    private func background(_ day: Date) -> Color {
        if isSelected(day) { return Theme.ink }
        return calendar.isDateInToday(day) ? Theme.pink : .clear
    }

    private func number(_ day: Date) -> Color {
        guard isSelected(day) else { return Theme.ink }
        return calendar.isDateInToday(day) ? Theme.pink : Theme.paper
    }
}
