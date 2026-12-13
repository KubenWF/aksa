import Foundation

/// Whether a session was changed away from the training it started from: a new name, or exercises
/// added, removed, renamed or moved. Different numbers or sets are not a change: they are what a
/// session is for, and the next one starts from them anyway.
enum TrainingChanges {
    static func differ(session name: String, exercises: [String], training trainingName: String, planned: [String]) -> Bool {
        clean(name) != clean(trainingName) || exercises.map(clean) != planned.map(clean)
    }

    private static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
