import Foundation
import SwiftData

/// Starts sessions from trainings, and knows what was done before.
struct TrainingBook {
    let context: ModelContext
    var calendar = Calendar.current

    /// Today's session of this training: the one already started, or a new one.
    func start(_ training: Training, now: Date) throws -> TrainingSession {
        let sessions = try context.fetch(FetchDescriptor<TrainingSession>())
        if let started = sessions.first(where: {
            $0.trainingName == training.name && calendar.isDate($0.date, inSameDayAs: now)
        }) {
            return started
        }

        let plan = training.orderedExercises.map {
            ExerciseLine(name: $0.name, weight: $0.weight, reps: $0.reps, note: $0.note)
        }
        let session = TrainingSession(date: now, trainingName: training.name)
        session.plannedName = training.name
        context.insert(session)
        for (index, line) in SessionPlan.lines(plan: plan, done: try doneExercises()).enumerated() {
            let exercise = SessionExercise(
                name: line.name, weight: line.weight, reps: line.reps, note: line.note, sortOrder: index
            )
            context.insert(exercise)
            exercise.session = session
            for (order, numbers) in line.sets.enumerated() {
                addSet(numbers, order: order, to: exercise)
            }
        }
        try context.save()
        return session
    }

    /// The session of a training planned in the calendar: the one started from that event, or one
    /// started now on the event's day and tied to it.
    func session(for event: CalendarEvent, training: Training) throws -> TrainingSession {
        if let linked = try linkedSession(eventID: event.id) { return linked }
        let session = try start(training, now: event.start)
        if session.calendarEventID == nil {
            session.calendarEventID = event.id
            try context.save()
        }
        return session
    }

    func linkedSession(eventID: String) throws -> TrainingSession? {
        try context.fetch(FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.calendarEventID == eventID })).first
    }

    func doneExercises() throws -> [DoneExercise] {
        try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.isDone })).compactMap(\.done)
    }

    /// Gives each exercise of a session from before sets its numbers as its one set, so it can
    /// take more.
    func giveSets(to session: TrainingSession) throws {
        let without = session.exercises.filter(\.sets.isEmpty)
        guard !without.isEmpty else { return }
        for exercise in without {
            addSet(SetLine(weight: exercise.weight, reps: exercise.reps), order: 0, to: exercise)
        }
        try context.save()
    }

    /// The training the session started from, while there is one.
    func training(of session: TrainingSession) throws -> Training? {
        let name = session.plannedName ?? session.trainingName
        return try context.fetch(FetchDescriptor<Training>()).first { $0.name == name }
    }

    /// Whether the session's name or exercises went their own way from its training, and the user
    /// has not yet said they were for this time only.
    func hasUnsavedChanges(_ session: TrainingSession) throws -> Bool {
        guard !session.changesKept, let training = try training(of: session) else { return false }
        return TrainingChanges.differ(
            session: session.trainingName, exercises: session.orderedExercises.map(\.name),
            training: training.name, planned: training.orderedExercises.map(\.name)
        )
    }

    /// Makes the training what the session became: its name, and its exercises in the session's
    /// order. An exercise already in the training keeps its note and numbers; a new one takes the
    /// numbers of its first set.
    func saveChanges(of session: TrainingSession, to training: Training) throws {
        var planned = training.exercises
        for (order, exercise) in session.orderedExercises.enumerated() {
            if let index = planned.firstIndex(where: { NameKey.of($0.name) == NameKey.of(exercise.name) }) {
                let kept = planned.remove(at: index)
                kept.name = exercise.name
                kept.sortOrder = order
            } else {
                let first = exercise.orderedSets.first?.line ?? SetLine(weight: exercise.weight, reps: exercise.reps)
                let added = PlannedExercise(name: exercise.name, weight: first.weight, reps: first.reps, note: exercise.note, sortOrder: order)
                context.insert(added)
                added.training = training
            }
        }
        for removed in planned {
            training.exercises.removeAll { $0 === removed }
            context.delete(removed)
        }
        training.name = session.trainingName
        session.plannedName = training.name
        session.changesKept = false
        try context.save()
    }

    @discardableResult
    func addSet(_ numbers: SetLine, order: Int, to exercise: SessionExercise) -> SessionSet {
        let set = SessionSet(weight: numbers.weight, reps: numbers.reps, sortOrder: order)
        context.insert(set)
        set.exercise = exercise
        return set
    }
}

extension SessionExercise {
    /// As history counts it, when it was done in a session.
    var done: DoneExercise? {
        guard isDone, let date = session?.date else { return nil }
        return DoneExercise(date: date, name: name, weight: weight, reps: reps, sets: setLines)
    }
}
