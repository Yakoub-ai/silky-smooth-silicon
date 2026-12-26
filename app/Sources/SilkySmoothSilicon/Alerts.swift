import Foundation
import UserNotifications

/// Notifications, and which screen opens when one is clicked.
@MainActor
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: ((Pane) -> Void)?
    private lazy var center: UNUserNotificationCenter = {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        return center
    }()

    /// Call at launch, so a click that starts the app is not missed.
    func start() { _ = center }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func send(_ title: String, _ body: String, opens pane: Pane) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["pane": pane.rawValue]
        // One per screen: a newer alert replaces the older one.
        center.add(UNNotificationRequest(identifier: pane.rawValue, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let name = response.notification.request.content.userInfo["pane"] as? String, let pane = Pane(rawValue: name) else { return }
        await MainActor.run { onOpen?(pane) }
    }
}
