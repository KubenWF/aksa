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
        context.insert(session)
        for (index, line) in SessionPlan.lines(plan: plan, done: try doneExercises()).enumerated() {
            let exercise = SessionExercise(
                name: line.name, weight: line.weight, reps: line.reps, note: line.note, sortOrder: index
            )
            context.insert(exercise)
            exercise.session = session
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
        try context.fetch(FetchDescriptor<SessionExercise>(predicate: #Predicate { $0.isDone })).compactMap { exercise in
            guard let date = exercise.session?.date else { return nil }
            return DoneExercise(date: date, name: exercise.name, weight: exercise.weight, reps: exercise.reps)
        }
    }
}
