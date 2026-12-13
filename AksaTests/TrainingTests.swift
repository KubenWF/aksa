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

    @Test func startsWithTheSetsOfLastTime() throws {
        let training = plan("1st", [("Pull Up", 75, 8)])
        let first = try book.start(training, now: day)
        let pullUp = first.orderedExercises[0]
        #expect(pullUp.setLines == [SetLine(weight: 75, reps: 8)])
        book.addSet(SetLine(weight: 80, reps: 6), order: 1, to: pullUp)
        book.addSet(SetLine(weight: 70, reps: 10), order: 2, to: pullUp)
        pullUp.takeTopSet()
        pullUp.isDone = true

        let second = try book.start(training, now: later(days: 2))
        #expect(second.orderedExercises[0].setLines.map(\.reps) == [8, 6, 10])
        #expect(second.orderedExercises[0].weight == 80)
    }

    @Test func aSessionFromBeforeSetsReadsAsOneSet() throws {
        let session = try book.start(plan("1st", [("Pull Up", 75, 8)]), now: day)
        let exercise = session.orderedExercises[0]
        exercise.sets.forEach(context.delete)
        exercise.sets = []
        #expect(exercise.setLines == [SetLine(weight: 75, reps: 8)])
        try book.giveSets(to: session)
        #expect(exercise.sets.count == 1)
    }

    @Test func theTopSetIsTheHeaviest() {
        let sets = [SetLine(weight: 80, reps: 10), SetLine(weight: 85, reps: 5), SetLine(weight: 85, reps: 6), SetLine()]
        #expect(SetLine.top(of: sets) == SetLine(weight: 85, reps: 6))
        #expect(SetLine.top(of: [SetLine(reps: 20), SetLine(reps: 25)]) == SetLine(reps: 25))
        #expect(SetLine.top(of: [SetLine()]) == nil)
    }

    @Test func bestCountsEverySet() {
        let done = [
            DoneExercise(date: day, name: "Pull Up", weight: 85, reps: 5, sets: [SetLine(weight: 85, reps: 5), SetLine(weight: 60, reps: 14)]),
        ]
        #expect(ExerciseHistory.best(of: "Pull Up", in: done) == ExerciseHistory.Best(weight: 85, reps: 14))
        #expect(ExerciseHistory.Best(weight: 85, reps: 14).isBeaten(by: [SetLine(weight: 50, reps: 15)]))
    }

    @Test func seesANewNameOrOtherExercisesButNotNumbers() {
        let plan = ["Squat", "Lunge"]
        #expect(!TrainingChanges.differ(session: "Legs ", exercises: ["Squat", "Lunge"], training: "Legs", planned: plan))
        #expect(TrainingChanges.differ(session: "Legs B", exercises: plan, training: "Legs", planned: plan))
        #expect(TrainingChanges.differ(session: "Legs", exercises: ["Squat"], training: "Legs", planned: plan))
        #expect(TrainingChanges.differ(session: "Legs", exercises: ["Squat", "Lunge", "Calf"], training: "Legs", planned: plan))
        #expect(TrainingChanges.differ(session: "Legs", exercises: ["Lunge", "Squat"], training: "Legs", planned: plan))
    }

    @Test func savesWhatTheSessionBecameToTheTraining() throws {
        let legs = plan("Legs", [("Squat", 100, 5), ("Lunge", 20, 10)])
        legs.orderedExercises[0].note = "slow"
        let session = try book.start(legs, now: day)
        #expect(try !book.hasUnsavedChanges(session))

        session.trainingName = "Legs B"
        let lunge = session.orderedExercises[1]
        session.exercises.removeAll { $0 === lunge }
        context.delete(lunge)
        let calf = SessionExercise(name: "Calf raise", weight: nil, reps: nil, note: "", sortOrder: 2)
        context.insert(calf)
        calf.session = session
        book.addSet(SetLine(weight: 40, reps: 15), order: 0, to: calf)
        #expect(try book.hasUnsavedChanges(session))

        try book.saveChanges(of: session, to: legs)
        #expect(legs.name == "Legs B")
        #expect(legs.orderedExercises.map(\.name) == ["Squat", "Calf raise"])
        #expect(legs.orderedExercises.map(\.note) == ["slow", ""])
        #expect(legs.orderedExercises[1].weight == 40)
        #expect(try context.fetchCount(FetchDescriptor<PlannedExercise>()) == 2)
        #expect(try !book.hasUnsavedChanges(session))
    }

    @Test func changesForThisTimeOnlyAreNotAskedAboutAgain() throws {
        let legs = plan("Legs", [("Squat", 100, 5)])
        let session = try book.start(legs, now: day)
        session.trainingName = "Legs light"
        session.changesKept = true
        #expect(try !book.hasUnsavedChanges(session))
        #expect(legs.name == "Legs")
        #expect(try book.training(of: session) === legs)
    }
}

