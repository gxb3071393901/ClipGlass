import AppKit
import UserNotifications

class Notifier {
  private static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }
  private static let authorizationLock = NSLock()
  private static var authorizationRequestInFlight = false
  private static var authorizationCallbacks: [(Bool) -> Void] = []

  static func authorize() {
    center.getNotificationSettings { settings in
      guard settings.authorizationStatus == .notDetermined else { return }
      requestAuthorizationIfNeeded { _ in }
    }
  }

  static func notify(body: String?, sound: NSSound?, revealContent: Bool = false) {
    let notificationBody = notificationBody(for: body, revealContent: revealContent)

    center.getNotificationSettings { settings in
      // Clipboard monitoring must never trigger a permission prompt by itself.
      // Authorization is requested only from the explicit settings button.
      guard isAuthorized(settings.authorizationStatus) else { return }
      deliver(body: notificationBody, sound: sound, settings: settings)
    }
  }

  static func notificationBody(for body: String?, revealContent: Bool) -> String {
    let genericBody = NSLocalizedString(
      "clipboard_history_item",
      bundle: .main,
      value: "Clipboard item",
      comment: "Privacy-preserving clipboard notification"
    )
    return revealContent ? (body ?? genericBody) : genericBody
  }

  private static func requestAuthorizationIfNeeded(_ completion: @escaping (Bool) -> Void) {
    authorizationLock.lock()
    authorizationCallbacks.append(completion)
    guard !authorizationRequestInFlight else {
      authorizationLock.unlock()
      return
    }
    authorizationRequestInFlight = true
    authorizationLock.unlock()

    center.requestAuthorization(options: [.alert, .sound]) { granted, error in
      if let error {
        NSLog("Failed to authorize notifications: \(error)")
      }

      authorizationLock.lock()
      let callbacks = authorizationCallbacks
      authorizationCallbacks.removeAll()
      authorizationRequestInFlight = false
      authorizationLock.unlock()

      callbacks.forEach { $0(granted) }
    }
  }

  private static func isAuthorized(_ status: UNAuthorizationStatus) -> Bool {
    switch status {
    case .authorized, .provisional, .ephemeral:
      return true
    case .notDetermined, .denied:
      return false
    @unknown default:
      return false
    }
  }

  private static func deliver(
    body: String,
    sound: NSSound?,
    settings: UNNotificationSettings
  ) {
    let content = UNMutableNotificationContent()
    content.title = AppBrand.displayName
    if settings.alertSetting == .enabled {
      content.body = body
    }

    let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    center.add(request) { error in
      if let error {
        NSLog("Failed to deliver notification: \(error)")
      } else if settings.soundSetting == .enabled {
        DispatchQueue.main.async {
          sound?.play()
        }
      }
    }
  }
}
