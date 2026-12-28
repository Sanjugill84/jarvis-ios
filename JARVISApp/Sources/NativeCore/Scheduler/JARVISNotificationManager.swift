//
//  JARVISNotificationManager.swift
//  JARVISApp
//
//  JARVIS Native Core — Notification and Event Manager
//  Manages local notifications, remote push (when available), and event-driven alerts.
//  Respects user notification settings and iOS background limits.
//

import Foundation
import UserNotifications

/// A JARVIS notification.
public struct JARVISNotification: Codable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let body: String
    public let category: NotificationCategory
    public let scheduledAt: Date?
    public let triggerInterval: TimeInterval?  // For repeating notifications
    public let userInfo: [String: AnyCodable]
    public var isDelivered: Bool
    public var deliveredAt: Date?

    public enum NotificationCategory: String, Codable, Sendable, CaseIterable {
        case taskComplete      = "task_complete"      // Remote task completed
        case missionUpdate     = "mission_update"     // Research mission progress
        case memorySynced      = "memory_synced"      // Memory synchronized
        case modelUpdate       = "model_update"       // New model available
        case systemAlert       = "system_alert"       // System health/issue
        case reminder          = "reminder"           // User reminder
        case connectionLost    = "connection_lost"    // Backend disconnected
        case connectionRestored = "connection_restored" // Backend reconnected
    }

    public init(id: String = UUID().uuidString, title: String, body: String,
                category: NotificationCategory, scheduledAt: Date? = nil,
                triggerInterval: TimeInterval? = nil,
                userInfo: [String: AnyCodable] = [:],
                isDelivered: Bool = false, deliveredAt: Date? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.category = category
        self.scheduledAt = scheduledAt
        self.triggerInterval = triggerInterval
        self.userInfo = userInfo
        self.isDelivered = isDelivered
        self.deliveredAt = deliveredAt
    }
}

/// Notification Manager — manages local and remote notifications.
@MainActor
public final class JARVISNotificationManager: ObservableObject, Sendable {
    public static let shared = JARVISNotificationManager()

    @Published public var isAuthorized = false
    @Published public var notificationSettings: UNAuthorizationStatus = .notDetermined
    @Published public var recentNotifications: [JARVISNotification] = []

    private let notificationCenter = UNUserNotificationCenter.current()
    private let maxRecentNotifications = 50

    private init() {}

    /// Request notification authorization from the user.
    public func requestAuthorization(options: UNAuthorizationOptions = [.alert, .sound, .badge]) async -> Bool {
        do {
            let granted = try await notificationCenter.requestAuthorization(options: options)
            await MainActor.run {
                self.isAuthorized = granted
                self.notificationSettings = granted ? .authorized : .denied
            }
            return granted
        } catch {
            await MainActor.run {
                self.isAuthorized = false
                self.notificationSettings = .denied
            }
            return false
        }
    }

    /// Check current authorization status.
    public func checkAuthorizationStatus() async {
        let settings = await notificationCenter.notificationSettings()
        await MainActor.run {
            self.notificationSettings = settings.authorizationStatus
            self.isAuthorized = settings.authorizationStatus == .authorized
        }
    }

    /// Schedule a local notification.
    public func schedule(_ notification: JARVISNotification) async {
        guard isAuthorized else {
            print("JARVISNotificationManager: Not authorized to send notifications")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.categoryIdentifier = notification.category.rawValue
        var userInfo: [AnyHashable: Any] = [:]
        for (key, value) in notification.userInfo {
            userInfo[key] = value.value
        }
        content.userInfo = userInfo

        var trigger: UNNotificationTrigger?
        if let scheduledAt = notification.scheduledAt {
            let triggerDate = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: scheduledAt)
            trigger = UNCalendarNotificationTrigger(dateMatching: triggerDate, repeats: false)
        } else if let interval = notification.triggerInterval {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        } else {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        }

        let request = UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger)

        do {
            try await notificationCenter.add(request)
            await MainActor.run {
                var notif = notification
                notif.isDelivered = true
                notif.deliveredAt = Date()
                recentNotifications.insert(notif, at: 0)
                if recentNotifications.count > maxRecentNotifications {
                    recentNotifications = Array(recentNotifications.prefix(maxRecentNotifications))
                }
            }
        } catch {
            print("JARVISNotificationManager: Failed to schedule notification: \(error)")
        }
    }

    /// Send an immediate notification.
    public func send(title: String, body: String, category: JARVISNotification.NotificationCategory = .systemAlert,
                     userInfo: [String: AnyCodable] = [:]) async {
        let notification = JARVISNotification(
            title: title, body: body, category: category, userInfo: userInfo
        )
        await schedule(notification)
    }

    /// Cancel a notification by ID.
    public func cancel(_ id: String) async {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [id])
        await MainActor.run {
            recentNotifications.removeAll { $0.id == id }
        }
    }

    /// Cancel all pending notifications.
    public func cancelAll() async {
        notificationCenter.removeAllPendingNotificationRequests()
        await MainActor.run {
            recentNotifications.removeAll()
        }
    }

    /// Get pending notification requests.
    public func getPendingRequests() async -> [UNNotificationRequest] {
        return await notificationCenter.pendingNotificationRequests()
    }

    /// Register notification categories for interactive actions.
    public func registerCategories() {
        let taskCompleteCategory = UNNotificationCategory(
            identifier: JARVISNotification.NotificationCategory.taskComplete.rawValue,
            actions: [
                UNNotificationAction(identifier: "VIEW_TASK", title: "View Task", options: .foreground),
                UNNotificationAction(identifier: "DISMISS", title: "Dismiss", options: .destructive)
            ],
            intentIdentifiers: [],
            options: .customDismissAction
        )

        let missionUpdateCategory = UNNotificationCategory(
            identifier: JARVISNotification.NotificationCategory.missionUpdate.rawValue,
            actions: [
                UNNotificationAction(identifier: "VIEW_MISSION", title: "View Mission", options: .foreground),
                UNNotificationAction(identifier: "DISMISS", title: "Dismiss", options: .destructive)
            ],
            intentIdentifiers: [],
            options: .customDismissAction
        )

        notificationCenter.setNotificationCategories([taskCompleteCategory, missionUpdateCategory])
    }

    /// Handle notification response (user tapped action).
    public func handleNotificationResponse(_ response: UNNotificationResponse) async {
        let category = response.notification.request.content.categoryIdentifier
        let action = response.actionIdentifier
        let userInfo = response.notification.request.content.userInfo

        await MainActor.run {
            // Post notification internally for observers
            NotificationCenter.default.post(
                name: .jarvisNotificationAction,
                object: nil,
                userInfo: [
                    "category": category,
                    "action": action,
                    "userInfo": userInfo
                ]
            )
        }
    }
}

// MARK: - Notification Name Extension

extension Notification.Name {
    public static let jarvisNotificationAction = Notification.Name("com.jarvis.notification.action")
}
