import Foundation

/// One exercise done on a day.
struct DoneExercise: Equatable {
    let date: Date
    let name: String
    let weight: Decimal?
    let reps: Int?
}

enum ExerciseHistory {
    /// Every time this exercise was done, in whichever training, oldest first.
    static func records(of name: String, in done: [DoneExercise]) -> [DoneExercise] {
        let key = NameKey.of(name)
        return done.filter { NameKey.of($0.name) == key }.sorted { $0.date < $1.date }
    }
}

/// An exercise as a plan or a new session states it.
struct ExerciseLine: Equatable {
    let name: String
    let weight: Decimal?
    let reps: Int?
    let note: String
}

enum SessionPlan {
    /// What a new session starts with: the plan's exercises, each with the numbers of the last time
    /// it was done. The plan's own numbers stand where there is none.
    static func lines(plan: [ExerciseLine], done: [DoneExercise]) -> [ExerciseLine] {
        plan.map { planned in
            let last = ExerciseHistory.records(of: planned.name, in: done).last
            return ExerciseLine(
                name: planned.name,
                weight: last?.weight ?? planned.weight,
                reps: last?.reps ?? planned.reps,
                note: planned.note
            )
        }
    }
}
