import Foundation

/// One line of a note being written.
struct NoteLine: Equatable, Identifiable, Sendable {
    var id = UUID()
    var text: String
    var isTodo = false
    var isDone = false
}

/// Writing a note line by line, as in Notion: Return starts a new line of the same kind, "[]" at
/// the start of a line makes it a to-do, and deleting at the start of a line joins it to the one
/// above.
///
/// iOS tells a text field nothing about a delete in front of its text, so each field holds an
/// invisible mark first: a delete at the start removes the mark, and that is how it shows.
enum NoteLines {
    static let mark = "\u{200B}"
    private static let todoPrefixes = ["- [ ] ", "[ ] ", "[] "]

    /// What a line's field holds.
    static func fieldText(_ line: NoteLine) -> String {
        mark + line.text
    }

    /// Applies what was typed into the field of the line at `index`, and returns the line to put
    /// the cursor in when it moves.
    @discardableResult
    static func type(_ field: String, at index: Int, in lines: inout [NoteLine]) -> Int? {
        guard lines.indices.contains(index) else { return nil }
        guard field.hasPrefix(mark) else { return deleteAtStart(field, at: index, in: &lines) }

        let typed = String(field.dropFirst(mark.count)).replacingOccurrences(of: mark, with: "")
        let parts = typed.components(separatedBy: "\n")
        if parts.count == 1 {
            setText(typed, of: index, in: &lines)
            return nil
        }

        // Return on an empty to-do ends the list, as in Notion.
        if lines[index].isTodo, parts.allSatisfy(\.isEmpty), lines[index].text.isEmpty {
            lines[index].isTodo = false
            lines[index].isDone = false
            return index
        }

        setText(parts[0], of: index, in: &lines)
        let kind = lines[index].isTodo
        let added = parts.dropFirst().map { NoteLine(text: $0, isTodo: kind) }
        lines.insert(contentsOf: added, at: index + 1)
        return index + added.count
    }

    /// Turns a line into a to-do, or a to-do back into text.
    static func toggleTodo(at index: Int, in lines: inout [NoteLine]) {
        guard lines.indices.contains(index) else { return }
        lines[index].isTodo.toggle()
        lines[index].isDone = false
    }

    /// The lines worth keeping: empty ones are dropped.
    static func kept(_ lines: [NoteLine]) -> [NoteLine] {
        lines.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Something to write in: a note always shows at least one line.
    static func editable(_ lines: [NoteLine]) -> [NoteLine] {
        lines.isEmpty ? [NoteLine(text: "")] : lines
    }

    private static func deleteAtStart(_ field: String, at index: Int, in lines: inout [NoteLine]) -> Int? {
        let rest = field.replacingOccurrences(of: mark, with: "")
        // A to-do first becomes text, as in Notion; text then joins the line above.
        if lines[index].isTodo {
            lines[index].isTodo = false
            lines[index].isDone = false
            lines[index].text = rest
            return index
        }
        guard index > 0 else {
            lines[index].text = rest
            return index
        }
        lines[index - 1].text += rest
        lines.remove(at: index)
        return index - 1
    }

    private static func setText(_ text: String, of index: Int, in lines: inout [NoteLine]) {
        if !lines[index].isTodo, let prefix = todoPrefixes.first(where: text.hasPrefix) {
            lines[index].isTodo = true
            lines[index].text = String(text.dropFirst(prefix.count))
        } else {
            lines[index].text = text
        }
    }
}
