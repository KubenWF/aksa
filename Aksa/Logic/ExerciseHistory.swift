import Foundation

/// One set of an exercise: the weight lifted and how many times.
struct SetLine: Equatable {
    var weight: Decimal?
    var reps: Int?

    var isEmpty: Bool { weight == nil && reps == nil }

    /// The set that stands for all of them: the heaviest, the one with most reps among equals.
    static func top(of sets: [SetLine]) -> SetLine? {
        sets.filter { !$0.isEmpty }.max { ($0.weight ?? 0, $0.reps ?? 0) < ($1.weight ?? 0, $1.reps ?? 0) }
    }
}

/// One exercise done on a day.
struct DoneExercise: Equatable {
    let date: Date
    let name: String
    /// The top set's numbers.
    let weight: Decimal?
    let reps: Int?
    let sets: [SetLine]

    /// `sets` left out: one set of these numbers, as in a session from before sets.
    init(date: Date, name: String, weight: Decimal?, reps: Int?, sets: [SetLine]? = nil) {
        self.date = date
        self.name = name
        self.weight = weight
        self.reps = reps
        self.sets = sets ?? [SetLine(weight: weight, reps: reps)]
    }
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

        /// With every set of one more time.
        func including(_ sets: [SetLine]) -> Best {
            sets.reduce(self) { $0.including(weight: $1.weight, reps: $1.reps) }
        }

        /// Whether any of these sets goes past the best, which must already have something in it.
        func isBeaten(by sets: [SetLine]) -> Bool {
            sets.contains { isBeaten(weight: $0.weight, reps: $0.reps) }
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

    /// The best of every set of every time this exercise was done, in whichever training.
    static func best(of name: String, in done: [DoneExercise]) -> Best {
        records(of: name, in: done).reduce(Best()) { $0.including($1.sets) }
    }
}

/// An exercise as a plan or a new session states it.
struct ExerciseLine: Equatable {
    let name: String
    let weight: Decimal?
    let reps: Int?
    let note: String
    /// A new session's sets; a plan has none of its own.
    var sets: [SetLine] = []
}

enum SessionPlan {
    /// What a new session starts with: the plan's exercises, each with the sets of the last time it
    /// was done. Where there is none, one set of the plan's numbers.
    static func lines(plan: [ExerciseLine], done: [DoneExercise]) -> [ExerciseLine] {
        plan.map { planned in
            let last = ExerciseHistory.records(of: planned.name, in: done).last
            let lastSets = last?.sets.filter { !$0.isEmpty } ?? []
            return ExerciseLine(
                name: planned.name,
                weight: last?.weight ?? planned.weight,
                reps: last?.reps ?? planned.reps,
                note: planned.note,
                sets: lastSets.isEmpty ? [SetLine(weight: planned.weight, reps: planned.reps)] : lastSets
            )
        }
    }
}
