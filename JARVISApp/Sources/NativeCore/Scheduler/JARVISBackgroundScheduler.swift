//
//  JARVISBackgroundScheduler.swift
//  JARVISApp
//
//  JARVIS Native Core — Background Work Scheduler
//  Manages scheduled, event-triggered, and background tasks.
//  Works within iOS background execution limitations.
//  Persistent task queue survives app termination and device reboot.
//

import Foundation

/// A scheduled or queued background task.
public struct BackgroundTask: Codable, Sendable, Identifiable {
    public let id: String
    public let type: TaskType
    public let payload: [String: AnyCodable]
    public var scheduledAt: Date
    public let deadline: Date?
    public let maxRetries: Int
    public var retryCount: Int
    public var status: TaskStatus
    public let createdAt: Date
    public var completedAt: Date?
    public var result: String?
    public var error: String?

    public enum TaskType: String, Codable, Sendable, CaseIterable {
        case memorySync        = "memory_sync"        // Sync memory with backend
        case modelUpdate       = "model_update"       // Check for model updates
        case diagnostics       = "diagnostics"        // Run device diagnostics
        case remoteTask        = "remote_task"        // Execute remote agent task
        case notificationCheck = "notification_check" // Check for new notifications
        case dataPrune         = "data_prune"         // Prune old memories/logs
        case healthCheck       = "health_check"       // Health check of backend
    }

    public enum TaskStatus: String, Codable, Sendable, CaseIterable {
        case pending      = "pending"
        case scheduled    = "scheduled"
        case running      = "running"
        case completed    = "completed"
        case failed       = "failed"
        case cancelled    = "cancelled"
        case retrying     = "retrying"
    }

    public init(id: String = UUID().uuidString, type: TaskType, payload: [String: AnyCodable] = [:],
                scheduledAt: Date = Date(), deadline: Date? = nil,
                maxRetries: Int = 3, retryCount: Int = 0,
                status: TaskStatus = .pending, createdAt: Date = Date(),
                completedAt: Date? = nil, result: String? = nil, error: String? = nil) {
        self.id = id
        self.type = type
        self.payload = payload
        self.scheduledAt = scheduledAt
        self.deadline = deadline
        self.maxRetries = maxRetries
        self.retryCount = retryCount
        self.status = status
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.result = result
        self.error = error
    }
}

/// Background Work Scheduler — manages persistent task queue and scheduling.
/// Tasks survive app termination and device reboot via file persistence.
@MainActor
public final class JARVISBackgroundScheduler: ObservableObject, Sendable {
    public static let shared = JARVISBackgroundScheduler()

    @Published public var tasks: [BackgroundTask] = []
    @Published public var isProcessing = false
    @Published public var lastRunAt: Date?

    private let tasksURL: URL
    private let processingQueue = DispatchQueue(label: "com.jarvis.background.scheduler", qos: .utility)
    private var isProcessingQueue = false

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.tasksURL = docs.appendingPathComponent("background_tasks.json", isDirectory: false)
        loadTasks()
    }

    /// Schedule a new background task.
    public func schedule(_ type: BackgroundTask.TaskType,
                         payload: [String: AnyCodable] = [:],
                         scheduledAt: Date = Date(),
                         deadline: Date? = nil,
                         maxRetries: Int = 3) -> String {
        let task = BackgroundTask(
            type: type,
            payload: payload,
            scheduledAt: scheduledAt,
            deadline: deadline,
            maxRetries: maxRetries
        )
        tasks.append(task)
        saveTasks()
        return task.id
    }

    /// Cancel a task by ID.
    public func cancelTask(_ id: String) {
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].status = .cancelled
            saveTasks()
        }
    }

    /// Get pending tasks (scheduled, retrying with backoff elapsed, or ready to run).
    public var pendingTasks: [BackgroundTask] {
        return tasks.filter { $0.status == .pending || $0.status == .scheduled || $0.status == .retrying }
            .filter { $0.scheduledAt <= Date() }
            .sorted { $0.scheduledAt < $1.scheduledAt }
    }

    /// Get failed tasks that can be retried.
    public var retryableTasks: [BackgroundTask] {
        return tasks.filter { task in
            task.status == .failed && task.retryCount < task.maxRetries
        }.sorted { $0.createdAt < $1.createdAt }
    }

    /// Get all tasks sorted by creation date.
    public var allTasks: [BackgroundTask] {
        return tasks.sorted { $0.createdAt > $1.createdAt }
    }

    /// Mark a task as completed.
    public func completeTask(_ id: String, result: String? = nil) {
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].status = .completed
            tasks[idx].completedAt = Date()
            tasks[idx].result = result
            saveTasks()
        }
    }

    /// Mark a task as failed (may be retried).
    public func failTask(_ id: String, error: String) {
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].retryCount += 1
            if tasks[idx].retryCount >= tasks[idx].maxRetries {
                tasks[idx].status = .failed
                tasks[idx].completedAt = Date()
                tasks[idx].error = error
            } else {
                tasks[idx].status = .retrying
                tasks[idx].error = error
                // Schedule retry with backoff
                let backoffSeconds = pow(2.0, Double(tasks[idx].retryCount)) * 60.0
                tasks[idx].scheduledAt = Date().addingTimeInterval(backoffSeconds)
            }
            saveTasks()
        }
    }

    /// Process all pending and retryable tasks.
    /// Called periodically by the app or when network becomes available.
    public func processPendingTasks() async {
        guard !isProcessingQueue else { return }
        isProcessingQueue = true
        isProcessing = true
        lastRunAt = Date()

        defer {
            isProcessingQueue = false
            isProcessing = false
        }

        let tasksToProcess = pendingTasks + retryableTasks
        guard !tasksToProcess.isEmpty else { return }

        for task in tasksToProcess {
            // Check deadline
            if let deadline = task.deadline, deadline < Date(),
               let idx = firstIndex(of: task.id) {
                tasks[idx].status = .failed
                tasks[idx].error = "Task expired before execution"
                saveTasks()
                continue
            }

            // Execute task
            let result = await executeTask(task)
            switch result {
            case .success(let output):
                completeTask(task.id, result: output)
            case .failure(let error):
                failTask(task.id, error: error)
            }
        }
    }

    private func firstIndex(of id: String) -> Int? {
        return tasks.firstIndex(where: { $0.id == id })
    }

    /// Execute a single background task.
    private func executeTask(_ task: BackgroundTask) async -> TaskResult {
        switch task.type {
        case .memorySync:
            return await syncMemoryWithBackend()
        case .modelUpdate:
            return await checkForModelUpdates()
        case .diagnostics:
            return await runDeviceDiagnostics()
        case .remoteTask:
            return await executeRemoteTask(task.payload)
        case .notificationCheck:
            return await checkForNotifications()
        case .dataPrune:
            return await pruneOldData()
        case .healthCheck:
            return await performHealthCheck()
        }
    }

    private enum TaskResult {
        case success(String?)
        case failure(String)
    }

    // MARK: - Task Implementations

    private func syncMemoryWithBackend() async -> TaskResult {
        // Placeholder: would sync local memory with JARVIS backend via MCP
        return .success("Memory synced")
    }

    private func checkForModelUpdates() async -> TaskResult {
        // Placeholder: would check for new model versions
        return .success("No model updates available")
    }

    private func runDeviceDiagnostics() async -> TaskResult {
        // Placeholder: would run device diagnostics
        return .success("Diagnostics complete")
    }

    private func executeRemoteTask(_ payload: [String: AnyCodable]) async -> TaskResult {
        // Placeholder: would execute a remote agent task via MCP
        return .success("Remote task completed")
    }

    private func checkForNotifications() async -> TaskResult {
        // Placeholder: would check backend for new notifications
        return .success("No new notifications")
    }

    private func pruneOldData() async -> TaskResult {
        // Placeholder: would prune old logs and memories
        return .success("Data pruned")
    }

    private func performHealthCheck() async -> TaskResult {
        // Placeholder: would check backend health
        return .success("Backend healthy")
    }

    // MARK: - Persistence

    private func saveTasks() {
        if let data = try? JSONEncoder().encode(tasks) {
            try? data.write(to: tasksURL)
        }
    }

    private func loadTasks() {
        guard let data = try? Data(contentsOf: tasksURL),
              let decoded = try? JSONDecoder().decode([BackgroundTask].self, from: data) else { return }
        tasks = decoded
    }

    /// Clear all completed/failed tasks (keep pending).
    public func clearCompletedTasks() {
        tasks.removeAll { $0.status == .completed || $0.status == .failed || $0.status == .cancelled }
        saveTasks()
    }
}
