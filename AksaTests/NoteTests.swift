import Foundation
import SwiftData
import Testing
@testable import Aksa

/// Writing a note line by line, and keeping it under its event.
@MainActor
struct NoteTests {
    func typing(_ field: String, at index: Int, into lines: [NoteLine]) -> ([NoteLine], Int?) {
        var lines = lines
        let moveTo = NoteLines.type(field, at: index, in: &lines)
        return (lines, moveTo)
    }

    func field(_ text: String) -> String { NoteLines.mark + text }

    @Test func typingChangesTheLine() {
        let (lines, moveTo) = typing(field("Buy milk"), at: 0, into: [NoteLine(text: "Buy mil")])
        #expect(lines.map(\.text) == ["Buy milk"])
        #expect(moveTo == nil)
    }

    @Test func returnStartsANewLineOfTheSameKind() {
        let (lines, moveTo) = typing(field("Pack\nbag"), at: 0, into: [NoteLine(text: "Packbag", isTodo: true)])
        #expect(lines.map(\.text) == ["Pack", "bag"])
        #expect(lines.map(\.isTodo) == [true, true])
        #expect(moveTo == 1)
    }

    @Test func pastingSeveralLinesMakesSeveralLines() {
        let (lines, moveTo) = typing(field("a\nb\nc"), at: 0, into: [NoteLine(text: ""), NoteLine(text: "z")])
        #expect(lines.map(\.text) == ["a", "b", "c", "z"])
        #expect(moveTo == 2)
    }

    @Test func returnOnAnEmptyToDoEndsTheList() {
        let (lines, moveTo) = typing(field("\n"), at: 1, into: [NoteLine(text: "one", isTodo: true), NoteLine(text: "", isTodo: true)])
        #expect(lines.count == 2)
        #expect(lines.map(\.isTodo) == [true, false])
        #expect(moveTo == 1)
    }

    @Test(arguments: ["[] ", "[ ] ", "- [ ] "])
    func bracketsMakeAToDo(prefix: String) {
        let (lines, _) = typing(field(prefix + "Call mum"), at: 0, into: [NoteLine(text: "")])
        #expect(lines[0].isTodo)
        #expect(lines[0].text == "Call mum")
    }

    @Test func deletingAtTheStartJoinsTheLineAbove() {
        let (lines, moveTo) = typing("world", at: 1, into: [NoteLine(text: "hello "), NoteLine(text: "world")])
        #expect(lines.map(\.text) == ["hello world"])
        #expect(moveTo == 0)
    }

    @Test func deletingAtTheStartOfAToDoMakesItText() {
        let (lines, moveTo) = typing("Call", at: 1, into: [NoteLine(text: "a"), NoteLine(text: "Call", isTodo: true, isDone: true)])
        #expect(lines.map(\.text) == ["a", "Call"])
        #expect(lines[1].isTodo == false && lines[1].isDone == false)
        #expect(moveTo == 1)
    }

    @Test func deletingAtTheStartOfTheFirstLineKeepsIt() {
        let (lines, _) = typing("x", at: 0, into: [NoteLine(text: "x")])
        #expect(lines.map(\.text) == ["x"])
    }

    @Test func keepsTheNoteUnderItsEventAndDropsEmptyLines() throws {
        let container = try ModelContainer(for: EventNote.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let book = NoteBook(context: container.mainContext)
        try book.save([NoteLine(text: "Agenda"), NoteLine(text: "  "), NoteLine(text: "Slides", isTodo: true)], eventID: "e1", title: "Review", date: .now)
        #expect(try book.lines(for: "e1").map(\.text) == ["Agenda", "Slides"])

        try book.save([NoteLine(text: "Only this")], eventID: "e1", title: "Review", date: .now)
        #expect(try book.lines(for: "e1").map(\.text) == ["Only this"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<NoteBlock>()) == 1)

        try book.save([NoteLine(text: "")], eventID: "e1", title: "Review", date: .now)
        #expect(try book.note(for: "e1") == nil)
        #expect(try book.lines(for: "e2").isEmpty)
    }
}
