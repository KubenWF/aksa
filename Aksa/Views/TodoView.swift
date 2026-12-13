import SwiftData
import SwiftUI

/// The to-dos of one day, opening on today: tick them, tap one to change it, swipe to delete.
struct TodoView: View {
    @Binding var day: Date
    /// Set by the menu's + to add a to-do on the day shown.
    @Binding var adding: Bool

    @Query(sort: \TodoItem.created) private var items: [TodoItem]
    /// Read so that a tick redraws the list: the items alone do not change when one is ticked.
    @Query private var ticks: [TodoTick]
    @Environment(\.modelContext) private var modelContext
    @State private var editing: TodoSheet?

    private let calendar = Calendar.current

    var body: some View {
        List {
            dayBlock.blockRow()
            Section {
                if shown.isEmpty {
                    Text("Nothing to do. Add it with +.")
                        .foregroundStyle(Theme.quiet)
                        .paperRow()
                }
                ForEach(shown, id: \.item.persistentModelID) { todo in
                    TodoRow(item: todo.item, isDone: todo.isDone, toggle: { toggle(todo.item) }) {
                        editing = TodoSheet(item: todo.item)
                    }
                    .paperRow()
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(shown[index].item) }
                    try? modelContext.save()
                }
            } header: {
                SectionLabel(title: "To-do").listHeaderInsets()
            }
        }
        .listStyle(.plain)
        .onPaper()
        .foregroundStyle(Theme.ink)
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(Theme.pink.ignoresSafeArea(edges: .top))
        }
        .onChange(of: adding) { _, requested in
            guard requested else { return }
            adding = false
            editing = TodoSheet(item: nil)
        }
        .sheet(item: $editing) { sheet in
            TodoEditor(item: sheet.item, day: day)
        }
    }

    private var dayBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(Theme.mono(14))
                Spacer()
                StepArrows(unit: "day", canGoForward: true) { days in
                    day = calendar.date(byAdding: .day, value: days, to: day) ?? day
                }
            }
            if calendar.isDateInToday(day) {
                Tag(text: "Today", foreground: Theme.pink)
            }
            Text(shown.isEmpty ? "Free" : "\(doneCount) of \(shown.count)")
                .headline(64)
            Text(shown.isEmpty ? "nothing planned" : "done")
                .font(Theme.mono(13))
        }
        .onPinkBlock()
    }

    private var shown: [(item: TodoItem, isDone: Bool)] {
        _ = ticks
        return items.compactMap { item in
            TodoList.state(of: item.facts, on: day, today: .now, calendar: calendar).map { (item, $0) }
        }
    }

    private var doneCount: Int { shown.filter(\.isDone).count }

    private func toggle(_ item: TodoItem) {
        try? TodoBook(context: modelContext).toggle(item, on: day)
    }
}

/// A to-do to change, or nil to add one.
struct TodoSheet: Identifiable {
    let id = UUID()
    let item: TodoItem?
}

private struct TodoRow: View {
    let item: TodoItem
    let isDone: Bool
    let toggle: () -> Void
    let edit: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: toggle) {
                TickBox(isOn: isDone)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.text)
            .accessibilityValue(isDone ? "Done" : "Not done")
            Button(action: edit) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.text)
                        .font(Theme.grotesk(16))
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? Theme.quiet : Theme.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(TodoList.repeatLabel(of: item.weekdays, calendar: .current))
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.quiet)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Changes it")
        }
    }
}

/// Writes a to-do, and says whether it is for once or comes back on chosen weekdays.
struct TodoEditor: View {
    let item: TodoItem?
    let day: Date

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var text: String
    @State private var weekdays: Set<Int>
    @State private var failure: String?

    private let calendar = Calendar.current

    init(item: TodoItem?, day: Date) {
        self.item = item
        self.day = day
        _text = State(initialValue: item?.text ?? "")
        _weekdays = State(initialValue: Set(item?.weekdays ?? []))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SheetHeader(title: item == nil ? "New to-do" : "To-do")
            TextField("What to do", text: $text)
                .font(Theme.grotesk(24))
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
            VStack(alignment: .leading, spacing: 10) {
                Text("Repeat")
                    .font(Theme.mono())
                    .foregroundStyle(Theme.quiet)
                HStack(spacing: 6) {
                    choice("Once", isChosen: weekdays.isEmpty) { weekdays = [] }
                    choice("Every day", isChosen: weekdays.count == 7) { weekdays = Set(1 ... 7) }
                }
                HStack(spacing: 4) {
                    ForEach(TodoList.weekOrder(calendar), id: \.self) { weekday in
                        choice(calendar.veryShortWeekdaySymbols[weekday - 1], width: 22, isChosen: weekdays.contains(weekday)) {
                            if weekdays.contains(weekday) { weekdays.remove(weekday) } else { weekdays.insert(weekday) }
                        }
                        .accessibilityLabel(calendar.weekdaySymbols[weekday - 1])
                    }
                }
                Footnote(footnote)
            }
            if let failure { Footnote(failure) }
            Spacer()
        }
        .padding(Theme.margin)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if item != nil {
                    Button("Delete", role: .destructive, action: delete)
                        .font(Theme.grotesk(16))
                        .padding(.vertical, 14)
                }
                Button("Save", action: save)
                    .buttonStyle(BlockButtonStyle())
                    .disabled(trimmed.isEmpty)
            }
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .onAppear { focused = item == nil }
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var footnote: String {
        let first = (item?.day ?? day).formatted(.dateTime.weekday(.abbreviated).day().month(.wide))
        return weekdays.isEmpty ? "For \(first); if not done, it moves to the next day." : "From \(first) on."
    }

    private func choice(_ title: String, width: CGFloat? = nil, isChosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Chip(isChosen: isChosen) { Text(title).frame(width: width) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        do {
            if let item {
                item.text = trimmed
                item.weekdays = weekdays.sorted()
                try modelContext.save()
            } else {
                try TodoBook(context: modelContext).add(trimmed, on: day, weekdays: Array(weekdays), now: .now)
            }
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func delete() {
        guard let item else { return }
        modelContext.delete(item)
        try? modelContext.save()
        dismiss()
    }
}

/// The to-dos of the day shown in Calendar: tap one to tick it, hold it to change it.
struct DayTodoRow: View {
    let day: Date
    let edit: (TodoItem?) -> Void

    @Query(sort: \TodoItem.created) private var items: [TodoItem]
    @Query private var ticks: [TodoTick]
    @Environment(\.modelContext) private var modelContext
    private let calendar = Calendar.current

    var body: some View {
        HStack(spacing: 0) {
            GutterLabel(text: "to-do")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button { edit(nil) } label: {
                        Label("To-do", systemImage: "plus")
                            .font(Theme.grotesk(13))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .border(Theme.ink, width: Theme.hairline)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add to-do")
                    ForEach(shown, id: \.item.persistentModelID) { todo in
                        Button {
                            try? TodoBook(context: modelContext).toggle(todo.item, on: day)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: todo.isDone ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 12))
                                Text(todo.item.text)
                                    .font(Theme.grotesk(13))
                                    .strikethrough(todo.isDone)
                            }
                            .lineLimit(1)
                            .foregroundStyle(todo.isDone ? Theme.quiet : Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(Theme.mist)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Change") { edit(todo.item) }
                        }
                        .accessibilityValue(todo.isDone ? "Done" : "Not done")
                    }
                }
                .padding(.trailing, Theme.margin)
            }
        }
        .padding(.vertical, 8)
        .foregroundStyle(Theme.ink)
    }

    private var shown: [(item: TodoItem, isDone: Bool)] {
        _ = ticks
        return items.compactMap { item in
            TodoList.state(of: item.facts, on: day, today: .now, calendar: calendar).map { (item, $0) }
        }
    }
}
