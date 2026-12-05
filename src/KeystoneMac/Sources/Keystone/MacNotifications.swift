import Foundation
import UserNotifications

/// A worded reminder, ready to schedule.
struct PlannedNotification: Equatable, Identifiable {
    let id: String
    let at: Date
    let title: String
    let body: String
}

/// Where reminders go (S-045). `MacNotifications` is macOS's Notification Centre; test and snapshot stores get
/// `MemoryNotifications`, so they never post to the person's Mac.
@MainActor
protocol NotificationScheduler: AnyObject {
    func isAllowed() async -> Bool
    /// Asks once (macOS shows its own prompt); false when refused.
    func requestPermission() async -> Bool
    /// Replaces every pending reminder of Keystone's with these.
    func replace(with reminders: [PlannedNotification]) async
}

@MainActor
final class MacNotifications: NotificationScheduler {
    private var center: UNUserNotificationCenter { .current() }

    func isAllowed() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func replace(with reminders: [PlannedNotification]) async {
        center.removeAllPendingNotificationRequests()
        guard await isAllowed() else { return }
        let calendar = Calendar.current
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.at)
            let request = UNNotificationRequest(identifier: reminder.id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }
}

@MainActor
final class MemoryNotifications: NotificationScheduler {
    var pending: [PlannedNotification] = []
    func isAllowed() async -> Bool { true }
    func requestPermission() async -> Bool { true }
    func replace(with reminders: [PlannedNotification]) async { pending = reminders }
}
