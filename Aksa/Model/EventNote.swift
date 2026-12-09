import Foundation
import SwiftData

/// What the user wrote under a Google Calendar event. It stays on the phone; Google only holds
/// the event. The title and date are copies, so the note still says what it was for if the event
/// goes.
@Model
final class EventNote {
    /// Google's ID of the event, or of one day of a repeating event.
    var eventID: String
    var title: String
    var date: Date

    @Relationship(deleteRule: .cascade, inverse: \NoteBlock.note)
    var blocks: [NoteBlock] = []

    init(eventID: String, title: String, date: Date) {
        self.eventID = eventID
        self.title = title
        self.date = date
    }

    var orderedBlocks: [NoteBlock] {
        blocks.sorted { $0.sortOrder < $1.sortOrder }
    }
}

/// One line of a note: text, or a to-do with its tick.
@Model
final class NoteBlock {
    var text: String
    var isTodo: Bool
    var isDone: Bool
    var sortOrder: Int
    var note: EventNote?

    init(text: String, isTodo: Bool, isDone: Bool, sortOrder: Int) {
        self.text = text
        self.isTodo = isTodo
        self.isDone = isDone
        self.sortOrder = sortOrder
    }
}
