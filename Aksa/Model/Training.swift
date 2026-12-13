import Foundation
import SwiftData

/// A training as planned: what a new session starts from.
@Model
final class Training {
    var name: String
    var sortOrder: Int

    @Relationship(deleteRule: .cascade, inverse: \PlannedExercise.training)
    var exercises: [PlannedExercise] = []

    init(name: String, sortOrder: Int) {
        self.name = name
        self.sortOrder = sortOrder
    }

    /// SwiftData keeps no order of its own in a relationship.
    var orderedExercises: [PlannedExercise] {
        exercises.sorted { $0.sortOrder < $1.sortOrder }
    }
}

@Model
final class PlannedExercise {
    var name: String
    /// In kilograms; nil for an exercise without weight.
    var weight: Decimal?
    var reps: Int?
    /// Whatever the numbers do not say: "12-15 reps + dropset".
    var note: String
    var sortOrder: Int
    var training: Training?

    init(name: String, weight: Decimal?, reps: Int?, note: String, sortOrder: Int) {
        self.name = name
        self.weight = weight
        self.reps = reps
        self.note = note
        self.sortOrder = sortOrder
    }
}

/// A training as done on a day. It holds copies, so changing or deleting the plan leaves it alone.
@Model
final class TrainingSession {
    var date: Date
    var trainingName: String
    /// The Google Calendar event this session was planned as, if any.
    var calendarEventID: String? = nil
    /// The training it started from, kept when the session is renamed.
    var plannedName: String? = nil
    /// The user said the changes made in it were for this time only.
    var changesKept: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \SessionExercise.session)
    var exercises: [SessionExercise] = []

    init(date: Date, trainingName: String) {
        self.date = date
        self.trainingName = trainingName
    }

    var orderedExercises: [SessionExercise] {
        exercises.sorted { $0.sortOrder < $1.sortOrder }
    }

    var doneCount: Int { exercises.filter(\.isDone).count }
}

@Model
final class SessionExercise {
    var name: String
    var weight: Decimal?
    var reps: Int?
    var note: String
    /// An exercise left unticked was skipped, and counts for nothing in its history.
    var isDone: Bool
    var sortOrder: Int
    var session: TrainingSession?

    /// Empty in a session from before sets, whose numbers are its one set.
    @Relationship(deleteRule: .cascade, inverse: \SessionSet.exercise)
    var sets: [SessionSet] = []

    init(name: String, weight: Decimal?, reps: Int?, note: String, sortOrder: Int, isDone: Bool = false) {
        self.name = name
        self.weight = weight
        self.reps = reps
        self.note = note
        self.sortOrder = sortOrder
        self.isDone = isDone
    }

    var orderedSets: [SessionSet] {
        sets.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// The sets as numbers; for a session from before sets, one made of its numbers.
    var setLines: [SetLine] {
        guard sets.isEmpty else { return orderedSets.map(\.line) }
        let only = SetLine(weight: weight, reps: reps)
        return only.isEmpty ? [] : [only]
    }

    /// Keeps the exercise's own numbers on its top set, for the history and older readers.
    func takeTopSet() {
        let top = SetLine.top(of: setLines)
        weight = top?.weight
        reps = top?.reps
    }
}

/// One set of an exercise in a session.
@Model
final class SessionSet {
    var weight: Decimal?
    var reps: Int?
    var sortOrder: Int
    var exercise: SessionExercise?

    init(weight: Decimal?, reps: Int?, sortOrder: Int) {
        self.weight = weight
        self.reps = reps
        self.sortOrder = sortOrder
    }

    var line: SetLine { SetLine(weight: weight, reps: reps) }
}
