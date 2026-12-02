import SwiftUI

struct RootView: View {
    enum Tab {
        case month, payments, settings
    }

    @State private var tab = Tab.month

    var body: some View {
        TabView(selection: $tab) {
            MonthView(openSettings: { tab = .settings })
                .tabItem { Label("Month", systemImage: "chart.pie") }
                .tag(Tab.month)
            PaymentsView()
                .tabItem { Label("Payments", systemImage: "list.bullet") }
                .tag(Tab.payments)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
    }
}
