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
}
