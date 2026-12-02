import SwiftData
import SwiftUI

@main
struct AksaApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(Store.container)
    }
}
