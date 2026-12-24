import UserNotifications
import WaypointKit

/// Alerts for quest reminders and focus timers. The phone keeps and delivers them; nothing is sent anywhere.
@MainActor final class QuestReminders: NSObject, UNUserNotificationCenterDelegate {
    enum Choice { case open, complete, snooze }
    private static let category = "quest", complete = "complete", snooze = "snooze"
    private let center = UNUserNotificationCenter.current()
    private var answer: (Choice, UUID) -> Void = { _, _ in }

    /// Must run before the app finishes launching, so a tapped alert that opened the app still arrives.
    func start(answer: @escaping (Choice, UUID) -> Void) {
        self.answer = answer
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: [
            UNNotificationAction(identifier: Self.complete, title: tr("Complete")),
            UNNotificationAction(identifier: Self.snooze, title: tr("Snooze 10 min")),
        ], intentIdentifiers: [])])
    }

    /// Replaces every waiting alert with what the quests need now. Alerts make no sound while someone is being guided.
    func sync(_ book: QuestBook, quiet: Bool, uptime: TimeInterval, now: Date, bootID: String) {
        center.removeAllPendingNotificationRequests()
        let due = book.quests.filter { $0.completedAt == nil && ($0.reminder ?? .distantPast) > now }.sorted { $0.reminder! < $1.reminder! }
        // iOS keeps 64 waiting alerts for an app.
        for quest in due.prefix(60) {
            var moment = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: quest.reminder!)
            moment.timeZone = .current
            add(quest, id: Self.reminder(quest.id), text: tr("A little reminder for your quest."), quiet: quiet, trigger: UNCalendarNotificationTrigger(dateMatching: moment, repeats: false))
        }
        if let focus = book.focus, focus.alerts == true, focus.status == .running, let quest = book.quests.first(where: { $0.id == focus.questID }) {
            let left = focus.secondsLeft(uptime: uptime, now: now, bootID: bootID)
            add(quest, id: Self.focus(quest.id), text: tr("Your focus time is finished. Ready to complete this quest?"), quiet: quiet, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(left, 1), repeats: false))
        }
    }
    /// Takes away alerts already shown for a quest that no longer needs them.
    func clear(_ quest: UUID) { center.removeDeliveredNotifications(withIdentifiers: [Self.reminder(quest), Self.focus(quest)]) }
    nonisolated static func reminder(_ quest: UUID) -> String { "reminder-\(quest.uuidString)" }
    nonisolated static func focus(_ quest: UUID) -> String { "focus-\(quest.uuidString)" }

    private func add(_ quest: Quest, id: String, text: String, quiet: Bool, trigger: UNNotificationTrigger) {
        let content = UNMutableNotificationContent()
        content.title = quest.title
        content.body = text
        content.categoryIdentifier = Self.category
        content.userInfo = ["quest": quest.id.uuidString]
        content.sound = quiet ? nil : .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let quest = (response.notification.request.content.userInfo["quest"] as? String).flatMap(UUID.init(uuidString:)), action = response.actionIdentifier
        Task { @MainActor in
            if let quest {
                switch action {
                case Self.complete: self.answer(.complete, quest)
                case Self.snooze: self.answer(.snooze, quest)
                case UNNotificationDefaultActionIdentifier: self.answer(.open, quest)
                default: break
                }
            }
            completionHandler()
        }
    }
}
