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

  static func notify(title: String = "LexiContext", body: String?, sound: NSSound? = nil) {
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
      title: "需要辅助功能权限",
      body: "请在「系统设置 → 隐私与安全性 → 辅助功能」中允许 LexiContext，以启用全局静默划词捕获。",
      sound: nil
    )
  }
}
