import SwiftData

/// The one database, shared by the app's screens and by the Log Payment action, which runs while
/// the app is not on screen.
enum Store {
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: Payment.self)
        } catch {
            fatalError("Aksa cannot open its database: \(error)")
        }
    }()
}
