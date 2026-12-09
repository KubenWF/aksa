import SwiftUI

/// A page to write in, line by line, as in Notion: Return starts a new line, "[]" at the start
/// makes a to-do, and a delete at the start of a line joins it to the one above.
struct NotesEditor: View {
    @Binding var lines: [NoteLine]
    var focus: FocusState<UUID?>.Binding

    private static let minimumHeight: CGFloat = 360
    private static let tickSide: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if line.isTodo {
                        Button { lines[index].isDone.toggle() } label: {
                            tick(line.isDone)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(line.isDone ? "Done" : "Not done")
                    }
                    TextField("", text: field(for: line.id), axis: .vertical)
                        .focused(focus, equals: line.id)
                        .font(Theme.text(17))
                        .strikethrough(line.isTodo && line.isDone)
                        .foregroundStyle(line.isTodo && line.isDone ? Theme.quiet : Theme.ink)
                        .accessibilityLabel(line.isTodo ? "To-do" : "Note")
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if lines.count == 1, lines[0].text.isEmpty, !lines[0].isTodo {
                Text("Write anything. Start a line with [] for a to-do.")
                    .font(Theme.text(17))
                    .foregroundStyle(Theme.quiet)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.minimumHeight, alignment: .topLeading)
        .contentShape(Rectangle())
        // A tap on the empty page below goes on writing at the end.
        .onTapGesture { focus.wrappedValue = lines.last?.id }
    }

    private func tick(_ isDone: Bool) -> some View {
        Rectangle()
            .fill(isDone ? Theme.ink : Theme.paper)
            .frame(width: Self.tickSide, height: Self.tickSide)
            .border(Theme.ink, width: Theme.hairline)
            .overlay {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.pink)
                }
            }
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
    }

    private func field(for id: UUID) -> Binding<String> {
        Binding {
            lines.first { $0.id == id }.map(NoteLines.fieldText) ?? NoteLines.mark
        } set: { typed in
            guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
            var edited = lines
            let moveTo = NoteLines.type(typed, at: index, in: &edited)
            lines = NoteLines.editable(edited)
            if let moveTo, lines.indices.contains(moveTo) {
                let target = lines[moveTo].id
                // The new line's field exists only after this change is drawn.
                Task { @MainActor in focus.wrappedValue = target }
            }
        }
    }
}

/// Over the keyboard while writing a note: the to-do switch for the line, and the way out.
struct NotesKeyboardBar: View {
    let isTodo: Bool
    let toggleTodo: () -> Void
    let done: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: toggleTodo) {
                Label(isTodo ? "Text" : "To-do", systemImage: isTodo ? "text.alignleft" : "checkmark.square")
                    .font(Theme.grotesk(16))
                    .padding(.horizontal, Theme.margin)
                    .frame(height: 48)
            }
            Spacer()
            Button(action: done) {
                Text("Done")
                    .font(Theme.grotesk(16))
                    .padding(.horizontal, Theme.margin)
                    .frame(height: 48)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink)
        .background(Theme.paper)
        .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: Theme.hairline) }
    }
}
