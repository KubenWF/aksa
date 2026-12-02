import Foundation
import UserNotifications

/// Notifications the day before each subscription renews. Everything pending is replaced each time,
/// so a changed or deleted subscription leaves no old reminder behind.
@MainActor
enum RenewalReminders {
    private static let hour = 10
    /// Enough to keep reminding for some months if Aksa is not opened.
    private static let renewalsAhead = 3
    /// iOS keeps no more pending notifications than this per app.
    private static let pendingLimit = 64

    private struct Reminder {
        let name: String
        let fireDate: Date
    }

    static func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func reschedule(_ subscriptions: [Subscription], now: Date = .now, calendar: Calendar = .current) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let reminders = subscriptions.filter(\.isCounted)
            .flatMap { upcoming(for: $0, now: now, calendar: calendar) }
            .sorted { $0.fireDate < $1.fireDate }
            .prefix(pendingLimit)

        for (index, reminder) in reminders.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "\(reminder.name) renews tomorrow"
            content.body = "Cancel today if you no longer use it."
            content.sound = .default
            let time = calendar.dateComponents([.year, .month, .day, .hour], from: reminder.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
            center.add(UNNotificationRequest(identifier: "renewal-\(index)", content: content, trigger: trigger))
        }
    }

    private static func upcoming(for subscription: Subscription, now: Date, calendar: Calendar) -> [Reminder] {
        let renewal = subscription.renewal(calendar: calendar)
        var date = subscription.nextPayment
        var reminders: [Reminder] = []
        for _ in 0..<renewalsAhead {
            if let dayBefore = calendar.date(byAdding: .day, value: -1, to: date),
               let fireDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayBefore),
               fireDate > now {
                reminders.append(Reminder(name: subscription.name, fireDate: fireDate))
            }
            date = renewal.next(after: date)
        }
        return reminders
    }
}
