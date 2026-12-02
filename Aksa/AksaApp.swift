import SwiftData
import SwiftUI

@main
struct AksaApp: App {
    var body: some Scene {
        WindowGroup {
            PaymentsView()
        }
        .modelContainer(Store.container)
    }
}
