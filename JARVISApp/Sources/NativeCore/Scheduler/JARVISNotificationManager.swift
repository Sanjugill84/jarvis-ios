import Foundation
import UserNotifications

/// Notification manager for JARVIS
@MainActor
final class JARVISNotificationManager: ObservableObject {
    static let shared = JARVISNotificationManager()

    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var pendingNotifications: [UNNotificationRequest] = []

    private init() {
        Task {
            await updateAuthorizationStatus()
        }
    }

    func requestAuthorization(options: UNAuthorizationOptions = [.alert, .sound, .badge]) async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: options)
            await updateAuthorizationStatus()
            return granted
        } catch {
            print("JARVISNotificationManager: Authorization failed: \(error)")
            return false
        }
    }

    func scheduleNotification(
        title: String,
        body: String,
        identifier: String,
        trigger: UNNotificationTrigger? = nil,
        category: String = "default",
        userInfo: [AnyHashable: Any] = [:]
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.userInfo = userInfo
        content.sound = .default

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("JARVISNotificationManager: Failed to schedule notification: \(error)")
            }
        }
        
        Task {
            await refreshPendingNotifications()
        }
    }

    func scheduleLocalNotification(
        title: String,
        body: String,
        after timeInterval: TimeInterval,
        identifier: String? = nil,
        repeats: Bool = false
    ) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: timeInterval, repeats: repeats)
        let id = identifier ?? UUID().uuidString
        scheduleNotification(title: title, body: body, identifier: id, trigger: trigger)
    }

    func scheduleDailyNotification(
        title: String,
        body: String,
        at hour: Int,
        minute: Int,
        identifier: String
    ) {
        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute
        
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        scheduleNotification(title: title, body: body, identifier: identifier, trigger: trigger)
    }

    func cancelNotification(_ identifier: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        Task {
            await refreshPendingNotifications()
        }
    }

    func cancelAllNotifications() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        Task {
            await refreshPendingNotifications()
        }
    }

    func registerCategories() {
        let voiceCategory = UNNotificationCategory(
            identifier: "voice",
            actions: [
                UNNotificationAction(identifier: "reply", title: "Reply", options: [.foreground]),
                UNNotificationAction(identifier: "dismiss", title: "Dismiss", options: [.destructive])
            ],
            intentIdentifiers: [],
            options: []
        )

        let inferenceCategory = UNNotificationCategory(
            identifier: "inference",
            actions: [
                UNNotificationAction(identifier: "view", title: "View Result", options: [.foreground]),
                UNNotificationAction(identifier: "dismiss", title: "Dismiss", options: [])
            ],
            intentIdentifiers: [],
            options: []
        )

        let systemCategory = UNNotificationCategory(
            identifier: "system",
            actions: [
                UNNotificationAction(identifier: "open", title: "Open App", options: [.foreground]),
                UNNotificationAction(identifier: "dismiss", title: "Dismiss", options: [])
            ],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current().setNotificationCategories([voiceCategory, inferenceCategory, systemCategory])
    }

    func handleNotificationResponse(_ response: UNNotificationResponse) {
        let category = response.notification.request.content.categoryIdentifier
        let action = response.actionIdentifier

        switch category {
        case "voice":
            handleVoiceNotification(action: action, userInfo: response.notification.request.content.userInfo)
        case "inference":
            handleInferenceNotification(action: action, userInfo: response.notification.request.content.userInfo)
        case "system":
            handleSystemNotification(action: action, userInfo: response.notification.request.content.userInfo)
        default:
            break
        }
    }

    private func handleVoiceNotification(action: String, userInfo: [AnyHashable: Any]) {
        switch action {
        case "reply":
            // Open app to voice view
            break
        case "dismiss":
            break
        default:
            break
        }
    }

    private func handleInferenceNotification(action: String, userInfo: [AnyHashable: Any]) {
        switch action {
        case "view":
            // Open app to chat view
            break
        case "dismiss":
            break
        default:
            break
        }
    }

    private func handleSystemNotification(action: String, userInfo: [AnyHashable: Any]) {
        switch action {
        case "open":
            // Open app
            break
        case "dismiss":
            break
        default:
            break
        }
    }

    private func updateAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    private func refreshPendingNotifications() async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        pendingNotifications = requests
    }
}

// MARK: - Notification Helpers

extension JARVISNotificationManager {
    func notifyInferenceComplete(model: String, tokensPerSecond: Double) {
        scheduleNotification(
            title: "Inference Complete",
            body: "\(model) generated at \(String(format: "%.1f", tokensPerSecond)) tok/s",
            identifier: "inference-\(Date().timeIntervalSince1970)",
            category: "inference"
        )
    }

    func notifyModelDownloadComplete(modelName: String) {
        scheduleNotification(
            title: "Model Ready",
            body: "\(modelName) has been downloaded and is ready to use",
            identifier: "model-download-\(modelName)",
            category: "system"
        )
    }

    func notifyModelDownloadFailed(modelName: String, error: String) {
        scheduleNotification(
            title: "Download Failed",
            body: "Failed to download \(modelName): \(error)",
            identifier: "model-download-failed-\(modelName)",
            category: "system"
        )
    }

    func notifyMCPConnected() {
        scheduleNotification(
            title: "JARVIS Connected",
            body: "Successfully connected to JARVIS MCP server",
            identifier: "mcp-connected",
            category: "system"
        )
    }

    func notifyMCPDisconnected() {
        scheduleNotification(
            title: "JARVIS Disconnected",
            body: "Lost connection to JARVIS MCP server",
            identifier: "mcp-disconnected",
            category: "system"
        )
    }

    func notifyBackgroundTaskComplete(taskName: String) {
        scheduleNotification(
            title: "Background Task Complete",
            body: "\(taskName) completed successfully",
            identifier: "bg-task-\(taskName)",
            category: "system"
        )
    }
}