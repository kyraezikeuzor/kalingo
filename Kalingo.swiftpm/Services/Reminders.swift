import Foundation
import UserNotifications

/// Puts ReminderPlanner's plan into iOS. Local only; no server and no network.
@MainActor
final class Reminders: NSObject, ObservableObject {
    @Published private(set) var status: UNAuthorizationStatus = .notDetermined
    var onOpenLesson: (() -> Void)?
    private var pending: Task<Void, Never>?

    func start() {
        UNUserNotificationCenter.current().delegate = self
        Task { await refreshStatus() }
    }

    func refreshStatus() async { status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }

    func askPermission() async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        await refreshStatus()
        return ok
    }

    /// Replaces every scheduled reminder. Runs one at a time, so quick changes can't leave duplicates.
    func reschedule(_ plan: [PlannedReminder]) {
        let earlier = pending
        pending = Task {
            await earlier?.value
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(ReminderPlanner.prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            center.removeAllDeliveredNotifications()
            for r in plan {
                let content = UNMutableNotificationContent()
                content.title = r.title
                content.body = r.body
                content.sound = .default
                try? await center.add(UNNotificationRequest(identifier: r.id, content: content,
                                                           trigger: UNCalendarNotificationTrigger(dateMatching: r.when, repeats: false)))
            }
        }
    }
}

extension Reminders: UNUserNotificationCenterDelegate {
    // Completion handlers, not the async versions: UIKit throws an exception unless the handler
    // is called on the main thread, and the async versions call it from a background one.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let ours = response.notification.request.identifier.hasPrefix(ReminderPlanner.prefix)
        nonisolated(unsafe) let done = done
        DispatchQueue.main.async {
            if ours { self.onOpenLesson?() }
            done()
        }
    }

    /// Already in the app: no need to interrupt.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        nonisolated(unsafe) let done = done
        DispatchQueue.main.async { done([]) }
    }
}
