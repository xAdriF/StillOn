import Foundation
import Observation
import ServiceManagement
import UserNotifications

/// Local notifications only. Nothing leaves the Mac and no notification content
/// contains project names, prompts or paths.
@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    private var isConfigured = false

    func configure() {
        guard !AppInfo.isRunningTests else { return }
        UNUserNotificationCenter.current().delegate = self
        isConfigured = true
    }

    func requestAuthorizationIfNeeded() {
        guard isConfigured else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, error in
                if let error {
                    Log.ui.debug("notification authorization error: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    func post(title: String, body: String, identifier: String) {
        guard isConfigured else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil
        let request = UNNotificationRequest(identifier: "\(identifier)-\(Int(Date().timeIntervalSince1970))",
                                            content: content,
                                            trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }
}

/// Launch at login through the modern `SMAppService` API.
@MainActor
@Observable
final class LaunchAtLoginManager {
    private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    private(set) var lastError: String?

    func refresh() {
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    func set(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
            lastError = nil
            refresh()
            return isEnabled == enabled
        } catch {
            lastError = error.localizedDescription
            Log.ui.error("launch at login failed: \(error.localizedDescription, privacy: .public)")
            refresh()
            return false
        }
    }
}
