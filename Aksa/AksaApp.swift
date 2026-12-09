import SwiftData
import SwiftUI

@main
struct AksaApp: App {
    @State private var google = GoogleAccount.fromBundle()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(google)
        }
        .modelContainer(Store.container)
    }
}
