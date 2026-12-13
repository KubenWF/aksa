import Foundation
import SwiftData

/// The one database, shared by the app's screens and by the Log Payment action, which runs while
/// the app is not on screen.
enum Store {
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(
                for: Payment.self, SpendingCategory.self, MerchantRule.self, Subscription.self,
                Training.self, PlannedExercise.self, TrainingSession.self, SessionExercise.self, SessionSet.self,
                FoodEntry.self, BodyWeight.self, EventNote.self, NoteBlock.self,
                TodoItem.self, TodoTick.self
            )
            let book = CategoryBook(context: ModelContext(container))
            try book.seedIfEmpty()
            if !UserDefaults.standard.bool(forKey: Preferences.subscriptionsCategoryAddedKey) {
                try book.addSubscriptionsCategory()
                UserDefaults.standard.set(true, forKey: Preferences.subscriptionsCategoryAddedKey)
            }
            return container
        } catch {
            fatalError("Aksa cannot open its database: \(error)")
        }
    }()
}
