import SwiftData
import SwiftUI

/// Adds an event to Google Calendar, or changes or deletes one, with a page of notes and to-dos
/// under it. The notes stay on the phone. An event on a calendar the user only reads can take
/// notes, but is not changed.
struct EventEditor: View {
    /// Nil adds a new event.
    let event: CalendarEvent?
    let saved: () -> Void

    @Environment(GoogleAccount.self) private var google
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Training.sortOrder) private var trainings: [Training]
    @State private var draft: EventDraft
    @State private var lines: [NoteLine] = [NoteLine(text: "")]
    @FocusState private var noteFocus: UUID?
    private let original: EventDraft
    @State private var working = false
    @State private var failure: String?
    @State private var confirmingDelete = false
    @FocusState private var titleFocused: Bool

    private let calendar = Calendar.current
    private static let firstHourOfAnAllDayEvent = 9

    init(draft: EventDraft, event: CalendarEvent?, saved: @escaping () -> Void) {
        self.event = event
        self.saved = saved
        _draft = State(initialValue: draft)
        original = draft
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(title: event == nil ? "New event" : "Event")
                VStack(alignment: .leading, spacing: 14) {
                    titleBlock
                    times
                    kindChips
                    if draft.kind == .training {
                        trainingChips
                    }
                }
                .disabled(!canEdit)
                Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
                NotesEditor(lines: $lines, focus: $noteFocus)
                if !canEdit {
                    Footnote("This calendar can only be read, so the event cannot be changed here.")
                } else if event != nil {
                    Button { confirmingDelete = true } label: {
                        Text("Delete event").underlinedLink()
                    }
                    .buttonStyle(.plain)
                }
            }
            .disabled(working)
            .padding(Theme.margin)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let focused = noteFocus, let index = lines.firstIndex(where: { $0.id == focused }) {
                NotesKeyboardBar(isTodo: lines[index].isTodo) {
                    NoteLines.toggleTodo(at: index, in: &lines)
                } done: {
                    noteFocus = nil
                }
            } else {
                Button(working ? "Saving…" : (event == nil ? "Add event" : "Save"), action: save)
                    .buttonStyle(BlockButtonStyle())
                    .disabled(!draft.isValid || working)
            }
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .tint(Theme.ink)
        .onAppear {
            if let event {
                lines = NoteLines.editable((try? NoteBook(context: modelContext).lines(for: event.id)) ?? [])
            } else {
                titleFocused = true
            }
        }
        .confirmationDialog("Delete \(draft.title.isEmpty ? "this event" : draft.title) from Google Calendar?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        }
        .alert("Google Calendar", isPresented: .constant(failure != nil)) {
            Button("OK") { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }

    /// The title on the kind's colour.
    private var titleBlock: some View {
        TextField("Title", text: $draft.title, axis: .vertical)
            .font(Theme.grotesk(32, relativeTo: .largeTitle))
            .tracking(-1.2)
            .lineLimit(1 ... 3)
            .focused($titleFocused)
            .submitLabel(.done)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(draft.kind.color)
            .overlay { CropMarks().stroke(Theme.ink, lineWidth: Theme.hairline).padding(6) }
            .accessibilityLabel("Title")
    }

    /// The four kinds side by side, each a small chip in its colour.
    private var kindChips: some View {
        HStack(spacing: 6) {
            ForEach(EventKind.allCases, id: \.self) { kind in
                Button {
                    draft.kind = kind
                    titleFocused = false
                } label: {
                    Chip(isChosen: kind == draft.kind) {
                        Rectangle()
                            .fill(kind.color)
                            .frame(width: 10, height: 10)
                            .border(Theme.ink, width: kind == .other ? Theme.hairline : 0)
                        Text(kind.name)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(kind == draft.kind ? .isSelected : [])
            }
        }
    }

    /// The trainings to plan, in a row that scrolls when they do not fit.
    private var trainingChips: some View {
        Group {
            if trainings.isEmpty {
                Footnote("No trainings yet. Make one in Training with New.")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(trainings) { training in
                            Button { pick(training) } label: {
                                Chip(isChosen: training.name == draft.trainingName) {
                                    Text(training.name)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(training.name == draft.trainingName ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }

    /// Choosing a training names the event after it, unless the title was typed.
    private func pick(_ training: Training) {
        if draft.title.trimmingCharacters(in: .whitespaces).isEmpty || draft.title == draft.trainingName {
            draft.title = training.name
        }
        draft.trainingName = training.name
        titleFocused = false
    }

    /// One line: the day, the hours, and whether it takes the whole day.
    private var times: some View {
        HStack(spacing: 6) {
            DatePicker("Day", selection: start, displayedComponents: .date)
            if draft.isAllDay {
                Text("–").foregroundStyle(Theme.quiet)
                DatePicker("Last day", selection: $draft.end, in: draft.start..., displayedComponents: .date)
            } else {
                DatePicker("Starts", selection: start, displayedComponents: .hourAndMinute)
                Text("–").foregroundStyle(Theme.quiet)
                DatePicker("Ends", selection: endTime, displayedComponents: .hourAndMinute)
            }
            Spacer(minLength: 4)
            Button { allDay.wrappedValue.toggle() } label: {
                HStack(spacing: 6) {
                    Rectangle()
                        .fill(draft.isAllDay ? Theme.ink : Theme.paper)
                        .frame(width: 12, height: 12)
                        .border(Theme.ink, width: Theme.hairline)
                    Text("All day").font(Theme.mono(11))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(draft.isAllDay ? .isSelected : [])
        }
        .labelsHidden()
        .font(Theme.text(14))
    }

    /// The end as a time of the start's day, or of the next when it would come first.
    private var endTime: Binding<Date> {
        Binding {
            draft.end
        } set: { picked in
            draft.end = EventDraft.end(atTimeOf: picked, after: draft.start, calendar: calendar)
        }
    }

    /// Moving the start moves the end with it, so the event keeps its length.
    private var start: Binding<Date> {
        Binding {
            draft.start
        } set: { newStart in
            draft.end = draft.end.addingTimeInterval(newStart.timeIntervalSince(draft.start))
            draft.start = newStart
        }
    }

    /// An all-day event runs from the first day to the last; a timed one made from it starts at nine.
    private var allDay: Binding<Bool> {
        Binding {
            draft.isAllDay
        } set: { isAllDay in
            if isAllDay {
                draft.start = calendar.startOfDay(for: draft.start)
                draft.end = max(calendar.startOfDay(for: draft.end), draft.start)
            } else {
                let start = calendar.date(bySettingHour: Self.firstHourOfAnAllDayEvent, minute: 0, second: 0, of: draft.start) ?? draft.start
                draft.start = start
                draft.end = start.addingTimeInterval(EventDraft.length)
            }
            draft.isAllDay = isAllDay
        }
    }

    private var canEdit: Bool { event?.canEdit ?? true }

    /// The notes of an event already in Google are kept first, so they are not lost when Google
    /// cannot be reached; a new event needs Google's ID before its notes can be kept.
    private func save() {
        run {
            let googleCalendar = GoogleCalendar(account: google)
            if let event {
                try keepNotes(eventID: event.id)
                if canEdit && draft != original {
                    try await googleCalendar.update(event, to: draft)
                }
            } else {
                let id = try await googleCalendar.create(draft)
                try keepNotes(eventID: id)
            }
        }
    }

    private func keepNotes(eventID: String) throws {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        try NoteBook(context: modelContext).save(lines, eventID: eventID, title: title, date: draft.start)
    }

    private func delete() {
        guard let event else { return }
        run {
            try await GoogleCalendar(account: google).delete(event)
            try NoteBook(context: modelContext).delete(eventID: event.id)
        }
    }

    private func run(_ change: @escaping @MainActor () async throws -> Void) {
        working = true
        Task {
            defer { working = false }
            do {
                try await change()
                saved()
                dismiss()
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

/// A small choice: black when chosen.
private struct Chip<Content: View>: View {
    let isChosen: Bool
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 6) {
            content
        }
        .font(Theme.grotesk(13))
        .lineLimit(1)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .foregroundStyle(isChosen ? Theme.paper : Theme.ink)
        .background(isChosen ? Theme.ink : Theme.paper)
        .border(Theme.ink, width: Theme.hairline)
        .contentShape(Rectangle())
    }
}
