import Foundation

/// One exercise done on a day.
struct DoneExercise: Equatable {
    let date: Date
    let name: String
    let weight: Decimal?
    let reps: Int?
}

enum ExerciseHistory {
    /// The heaviest weight and the most reps an exercise was done with, each on its own: the most
    /// reps may have been at a lighter weight.
    struct Best: Equatable {
        var weight: Decimal?
        var reps: Int?

        /// With one more time the exercise was done.
        func including(weight newWeight: Decimal?, reps newReps: Int?) -> Best {
            Best(weight: larger(weight, newWeight), reps: larger(reps, newReps))
        }

        /// Whether these numbers go past the best, which must already have something in it.
        func isBeaten(weight newWeight: Decimal?, reps newReps: Int?) -> Bool {
            if let newWeight, let weight, newWeight > weight { return true }
            if let newReps, let reps, newReps > reps { return true }
            return false
        }

        var isEmpty: Bool { weight == nil && reps == nil }

        private func larger<Value: Comparable>(_ first: Value?, _ second: Value?) -> Value? {
            switch (first, second) {
            case let (first?, second?): max(first, second)
            case let (first?, nil): first
            case let (nil, second): second
            }
        }
    }

    /// Every time this exercise was done, in whichever training, oldest first.
    static func records(of name: String, in done: [DoneExercise]) -> [DoneExercise] {
        let key = NameKey.of(name)
        return done.filter { NameKey.of($0.name) == key }.sorted { $0.date < $1.date }
    }

    /// The best of every time this exercise was done, in whichever training.
    static func best(of name: String, in done: [DoneExercise]) -> Best {
        records(of: name, in: done).reduce(Best()) { $0.including(weight: $1.weight, reps: $1.reps) }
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
