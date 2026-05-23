import SwiftUI
import UserNotifications

@main
struct DailyWordsWatchApp: App {
    private let notificationDelegate = DailyWordsNotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            DailyWordsView()
        }
    }
}

final class DailyWordsNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
