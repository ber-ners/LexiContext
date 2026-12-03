import AppKit
import UserNotifications

enum Notifier {
  nonisolated private static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

  static func authorize() {
    center.requestAuthorization(options: [.alert, .sound]) { _, error in
      if let error {
        NSLog("Failed to authorize notifications: \(error.localizedDescription)")
      }
    }
  }

  static func notify(title: String = "RiC", body: String?, sound: NSSound? = nil) {
    guard let body, !body.isEmpty else { return }

    authorize()

    center.getNotificationSettings { settings in
      guard settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional else {
        return
      }

      let isAlertEnabled = settings.alertSetting == .enabled
      let isSoundEnabled = settings.soundSetting == .enabled

      let content = UNMutableNotificationContent()
      if isAlertEnabled {
        content.title = title
        content.body = body
      }

      let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
      center.add(request) { error in
        if let error {
          NSLog("Failed to deliver notification: \(error.localizedDescription)")
        } else if isSoundEnabled, let sound {
          DispatchQueue.main.async {
            sound.play()
          }
        }
      }
    }
  }

  static func notifyAccessibilityRequired() {
    notify(
      title: NSLocalizedString("Accessibility Permission Required", comment: ""),
      body: NSLocalizedString("Allow RiC (Recall in Context) in System Settings → Privacy & Security → Accessibility to enable quiet global selection capture.", comment: ""),
      sound: nil
    )
  }
}
