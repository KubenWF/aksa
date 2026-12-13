import SwiftData
import SwiftUI

struct RootView: View {
    enum Area: String, CaseIterable {
        case calendar = "Calendar"
        case todo = "To-do"
        case money = "Money"
        case training = "Training"
        case diet = "Diet"
    }

    private enum Adding: String, Identifiable {
        case payment, training, food
        var id: String { rawValue }
    }

    @State private var area = Area.calendar
    @State private var adding: Adding?
    @State private var showingSettings = false
    @State private var addingEvent = false
    @State private var addingTodo = false
    /// Any moment of the day To-do shows.
    @State private var todoDay = Date.now
    /// Any moment of the day Calendar shows.
    @State private var calendarDay = Date.now
    @State private var trainingPath: [TrainingSession] = []
    /// Any moment of the day Diet shows. A food added with + belongs to it.
    @State private var dietDay = Date.now
    @State private var lastActive = Date.now
    @State private var typing = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $area) {
            ForEach(Area.allCases, id: \.self) { area in
                content(of: area)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(area)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typing {
                MenuBar(area: $area, addLabel: addLabel, add: add, openSettings: { showingSettings = true })
            }
        }
        .background(Theme.paper)
        .tint(Theme.ink)
        .sheet(item: $adding) { adding in
            switch adding {
            case .payment: PaymentEditor(payment: nil)
            case .training: TrainingPicker { trainingPath = [$0] }
            case .food: FoodEditor(food: nil, day: dietDay)
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            typing = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            typing = false
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                catchUpOnSubscriptions()
                showTodayOnANewDay()
            }
        }
    }

    @ViewBuilder
    private func content(of area: Area) -> some View {
        switch area {
        case .calendar: CalendarView(day: $calendarDay, adding: $addingEvent)
        case .todo: TodoView(day: $todoDay, adding: $addingTodo)
        case .money: MoneyView(openSettings: { showingSettings = true })
        case .training: TrainingView(path: $trainingPath)
        case .diet: DietView(day: $dietDay)
        }
    }

    private var addLabel: String {
        switch area {
        case .calendar: "Add event"
        case .todo: "Add to-do"
        case .money: "Add payment"
        case .training: "Start training"
        case .diet: "Add food"
        }
    }

    private func add() {
        switch area {
        case .calendar: addingEvent = true
        case .todo: addingTodo = true
        case .money: adding = .payment
        case .training: adding = .training
        case .diet: adding = .food
        }
    }

    /// A food added after midnight must not land on the day before, left on screen.
    private func showTodayOnANewDay() {
        if !Calendar.current.isDateInToday(lastActive) {
            dietDay = .now
            calendarDay = .now
            todoDay = .now
        }
        lastActive = .now
    }

    /// Records the payments that came due while Aksa was closed. A failure is tried again the next
    /// time the app is opened.
    private func catchUpOnSubscriptions() {
        try? SubscriptionBook(context: modelContext).recordDue(now: .now)
        if let subscriptions = try? modelContext.fetch(FetchDescriptor<Subscription>()) {
            RenewalReminders.reschedule(subscriptions)
        }
    }
}

/// The areas by name, the way to Settings, and the button that adds whatever fits the area
/// shown.
private struct MenuBar: View {
    @Binding var area: RootView.Area
    let addLabel: String
    let add: () -> Void
    let openSettings: () -> Void

    private static let height: CGFloat = 52

    var body: some View {
        HStack(spacing: 0) {
            BlockPicker(selection: $area, choices: RootView.Area.allCases, height: Self.height)
            Button(action: openSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: Self.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
            Button(action: add) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 64, height: Self.height)
                    .background(Theme.pink)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(addLabel)
        }
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
        }
        .background(Theme.paper)
    }
}
