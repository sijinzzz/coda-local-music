import Foundation
import UserNotifications

/// Daily 08:00 local notification with today's poem.
///
/// Local notifications need no special entitlement. If the user
/// declines permission, scheduling is skipped silently and the
/// widget still rotates daily on its own.
enum PoemNotifications {
    static func requestAuthorizationAndSchedule() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted { scheduleNextDays() }
                }
            case .authorized:
                scheduleNextDays()
            default:
                break
            }
        }
    }

    /// Schedules one notification per day for the next 7 days, at 08:00
    /// local time. Identifiers are date-based, so re-scheduling on each
    /// launch replaces the same days instead of duplicating them.
    static func scheduleNextDays(count: Int = 7) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        for offset in 0..<count {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let poem = PoemStore.poem(for: day)
            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = 8
            components.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let content = UNMutableNotificationContent()
            content.title = "每日诗词 · 《\(poem.title)》"
            content.body = "\(poem.author)：\(poem.famous)"
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "daily-poem-" + formatter.string(from: day),
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
    }
}
