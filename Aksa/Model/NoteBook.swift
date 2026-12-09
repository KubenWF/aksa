import Foundation
import SwiftData

/// The notes under calendar events, kept by the event's ID.
struct NoteBook {
    let context: ModelContext

    func note(for eventID: String) throws -> EventNote? {
        try context.fetch(FetchDescriptor<EventNote>(predicate: #Predicate { $0.eventID == eventID })).first
    }

    func lines(for eventID: String) throws -> [NoteLine] {
        try note(for: eventID)?.orderedBlocks.map {
            NoteLine(text: $0.text, isTodo: $0.isTodo, isDone: $0.isDone)
        } ?? []
    }

    /// Replaces the event's note with these lines; with none worth keeping, the note goes.
    func save(_ lines: [NoteLine], eventID: String, title: String, date: Date) throws {
        let kept = NoteLines.kept(lines)
        let existing = try note(for: eventID)
        guard !kept.isEmpty else {
            if let existing { context.delete(existing) }
            try context.save()
            return
        }

        let note = existing ?? EventNote(eventID: eventID, title: title, date: date)
        if existing == nil { context.insert(note) }
        note.title = title
        note.date = date
        for block in note.blocks { context.delete(block) }
        for (index, line) in kept.enumerated() {
            let block = NoteBlock(text: line.text, isTodo: line.isTodo, isDone: line.isDone, sortOrder: index)
            context.insert(block)
            block.note = note
        }
        try context.save()
    }

    func delete(eventID: String) throws {
        if let note = try note(for: eventID) {
            context.delete(note)
            try context.save()
        }
    }
}
