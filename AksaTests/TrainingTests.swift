import Foundation
import SwiftData
import Testing
@testable import Aksa

@MainActor
struct TrainingTests {
    let container: ModelContainer
    let context: ModelContext
    let book: TrainingBook
    let day = Date(timeIntervalSince1970: 1_790_000_000)

    init() throws {
        container = try ModelContainer(
            for: Training.self, TrainingSession.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = container.mainContext
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        book = TrainingBook(context: context, calendar: utc)
    }

    func later(days: Double) -> Date { day.addingTimeInterval(days * 86_400) }

    func plan(_ name: String, _ exercises: [(String, Decimal?, Int?)]) -> Training {
        let training = Training(name: name, sortOrder: 0)
        context.insert(training)
        for (index, exercise) in exercises.enumerated() {
            let planned = PlannedExercise(name: exercise.0, weight: exercise.1, reps: exercise.2, note: "", sortOrder: index)
            context.insert(planned)
            planned.training = training
        }
        return training
    }

    func event(_ id: String, at start: Date) -> CalendarEvent {
        CalendarEvent(
            id: id, calendarID: "primary", title: "Legs", start: start, end: start.addingTimeInterval(3600),
            isAllDay: false, location: "", colorHex: nil, kind: .training, trainingName: "Legs"
        )
    }

    @Test func startsAPlannedTrainingOnItsEventsDay() throws {
        let legs = plan("Legs", [("Squat", 100, 5)])
        let session = try book.session(for: event("e1", at: later(days: 2)), training: legs)
        #expect(session.date == later(days: 2))
        #expect(session.calendarEventID == "e1")
        #expect(session.orderedExercises.map(\.name) == ["Squat"])
    }

    @Test func opensTheSameSessionFromItsEventAgain() throws {
        let legs = plan("Legs", [("Squat", 100, 5)])
        let first = try book.session(for: event("e1", at: later(days: 2)), training: legs)
        first.orderedExercises[0].isDone = true
        let again = try book.session(for: event("e1", at: later(days: 2)), training: legs)
        #expect(again === first)
        #expect(try context.fetchCount(FetchDescriptor<TrainingSession>()) == 1)
    }

    @Test func tiesAnEventToTheSessionAlreadyStartedThatDay() throws {
        let legs = plan("Legs", [("Squat", 100, 5)])
        let started = try book.start(legs, now: later(days: 2))
        let fromEvent = try book.session(for: event("e1", at: later(days: 2).addingTimeInterval(600)), training: legs)
        #expect(fromEvent === started)
        #expect(started.calendarEventID == "e1")
    }

    @Test func startsFromThePlanTheFirstTime() throws {
        let session = try book.start(plan("1st", [("Pull Up", 75, 8), ("Push Ups", nil, 20)]), now: day)
        #expect(session.orderedExercises.map(\.name) == ["Pull Up", "Push Ups"])
        #expect(session.orderedExercises.map(\.weight) == [75, nil])
        #expect(session.orderedExercises.map(\.reps) == [8, 20])
        #expect(session.doneCount == 0)
    }

    @Test func startsFromTheLastDoneNumbersEvenOfAnotherTraining() throws {
        let first = try book.start(plan("1st", [("Seated Pull Up", 75, 8)]), now: day)
        first.orderedExercises[0].weight = 80
        first.orderedExercises[0].isDone = true
        let second = try book.start(plan("2nd", [("seated  pull up ", 75, 8)]), now: later(days: 1))
        #expect(second.orderedExercises[0].weight == 80)
    }

    @Test func aSkippedExerciseIsNotTheLastTime() throws {
        let training = plan("1st", [("Pull Up", 75, 8)])
        try book.start(training, now: day).orderedExercises[0].weight = 999
        #expect(try book.start(training, now: later(days: 2)).orderedExercises[0].weight == 75)
    }

    @Test func startingTwiceInADayReopensTheSession() throws {
        let training = plan("1st", [("Pull Up", 75, 8)])
        let morning = try book.start(training, now: day)
        #expect(try book.start(training, now: day.addingTimeInterval(60)) === morning)
        #expect(try book.start(training, now: later(days: 1)) !== morning)
    }

    @Test func deletingATrainingKeepsItsSessions() throws {
        let training = plan("1st", [("Pull Up", 75, 8)])
        _ = try book.start(training, now: day)
        context.delete(training)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<PlannedExercise>()) == 0)
        #expect(try context.fetch(FetchDescriptor<TrainingSession>()).first?.exercises.count == 1)
    }

    @Test func deletingASessionDeletesItsExercises() throws {
        let session = try book.start(plan("1st", [("Pull Up", 75, 8)]), now: day)
        context.delete(session)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<SessionExercise>()) == 0)
    }

    @Test func historyIsOldestFirstAndOfOneExercise() {
        let done = [
            DoneExercise(date: later(days: 3), name: "Pull Up", weight: 80, reps: 8),
            DoneExercise(date: day, name: "pull up", weight: 75, reps: 8),
            DoneExercise(date: day, name: "Push Ups", weight: nil, reps: 20),
        ]
        #expect(ExerciseHistory.records(of: "Pull Up", in: done).map(\.weight) == [75, 80])
    }

    @Test func bestTakesTheHeaviestWeightAndTheMostRepsApart() {
        let done = [
            DoneExercise(date: day, name: "Pull Up", weight: 80, reps: 6),
            DoneExercise(date: later(days: 3), name: "pull up", weight: 70, reps: 12),
            DoneExercise(date: later(days: 5), name: "Pull Up", weight: nil, reps: nil),
            DoneExercise(date: day, name: "Push Ups", weight: nil, reps: 40),
        ]
        #expect(ExerciseHistory.best(of: "Pull Up", in: done) == ExerciseHistory.Best(weight: 80, reps: 12))
        #expect(ExerciseHistory.best(of: "Push Ups", in: done) == ExerciseHistory.Best(weight: nil, reps: 40))
        #expect(ExerciseHistory.best(of: "Squat", in: done).isEmpty)
    }

    @Test func aNewBestBeatsEitherNumber() {
        let best = ExerciseHistory.Best(weight: 80, reps: 12)
        #expect(best.isBeaten(weight: Decimal(string: "82.5"), reps: 5))
        #expect(best.isBeaten(weight: 60, reps: 13))
        #expect(!best.isBeaten(weight: 80, reps: 12))
        #expect(!best.isBeaten(weight: nil, reps: nil))
        #expect(best.including(weight: Decimal(string: "82.5"), reps: 5) == ExerciseHistory.Best(weight: Decimal(string: "82.5"), reps: 12))
    }
}
